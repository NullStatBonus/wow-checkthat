-- Real behavior for Blizzard's pure-Lua UI helpers, for the fake client's offline level 8 (#371).
-- return function(env) -> defs: a global path ("CreateFramePool", "LinkUtil.RegisterLinkHandler") mapped to its value.
-- The harness installs a def only where the client has that name and nothing real set it.
-- Other globals (CreateFrame, C_AddOns, GameTooltip, colors) are read at call time: the fake client is built after this file loads.
-- Source: Blizzard_SharedXMLBase, Blizzard_SharedXML, Blizzard_UIPanelTemplates (era and forever). Own compact code, same behavior.
-- A choice the source does not settle says "(unmeasured, chosen)". Each such line names its gap id from tools/ctprobe/gaps.json (for example gap M7).
local unpack = unpack or table.unpack
local floor, ceil, sqrt = math.floor, math.ceil, math.sqrt

-- CreateFromMixins / Mixin of Blizzard_SharedXMLBase/Mixin.lua, kept local so this file needs no global.
local function mix(o, ...)
    for i = 1, select("#", ...) do for k, v in pairs((select(i, ...))) do o[k] = v end end
    return o
end
local function fromMixins(...) return mix({}, ...) end
local function noop() end
-- Keeps where an error started until the error handler gets it (H.noteError, #1154).
local noteError = function(e) return e end
-- A call that fails the way the game reports it: through the error handler, without stopping the caller (assertsafe).
local function soft(msg)
    local get = _G.geterrorhandler
    local h = get and get()
    if h then h(msg) end
end
-- Calls obj:method(...) when obj has it (the fake frames may lack a child region or a method).
local function call(obj, method, ...)
    local t = type(obj)
    if (t == "table" or t == "userdata") and type(obj[method]) == "function" then return obj[method](obj, ...) end
end
-- SharedXML/PixelUtil.lua, MixinUtil.lua and SharedXMLBase/TextureUtil.lua.
local function textureHelpers(defs, era)
    defs["PixelUtil.ConvertPixelsToUIForRegion"] = function(pixels, region)
        return _G.PixelUtil.GetNearestPixelSize(pixels, region:GetEffectiveScale())
    end
    if not era then
        defs["PixelUtil.SetRoundLayoutToNearestPixelRecursively"] = function(frame, enabled)
            frame:SetRoundLayoutToNearestPixel(enabled)
            for _, region in ipairs({ frame:GetRegions() }) do region:SetRoundLayoutToNearestPixel(enabled) end
            for _, child in ipairs({ frame:GetChildren() }) do _G.PixelUtil.SetRoundLayoutToNearestPixelRecursively(child, enabled) end
        end
    end
    defs["TextureLoadingGroupMixin.AddTexture"] = function(self, texture)
        self.textures = self.textures or {}
        self.textures[texture] = true
    end
    defs["TextureLoadingGroupMixin.RemoveTexture"] = function(self, texture)
        if self.textures then self.textures[texture] = nil end
    end
    defs["TextureLoadingGroupMixin.Reset"] = function(self) self.textures = nil end
    defs["TextureLoadingGroupMixin.EnumerateTextures"] = function(self)
        if self.textures then return pairs(self.textures) end
        return _G.nop
    end
    defs["TextureLoadingGroupMixin.IsFullyLoaded"] = function(self)
        if self.textures then
            for texture in pairs(self.textures) do if not texture:IsObjectLoaded() then return false end end
        end
        return true
    end
    local names = { GUIDE = "Leader", TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS", NONE = "DPS" }
    for path, suffix in pairs({ GetIconForRole = "", GetMicroIconForRole = "-Micro-GroupFinder",
        GetBackgroundForRole = "-Background", ["TextureUtil.GetSmallIconForRole"] = "-Micro" }) do
        defs[path] = function(role, disabled)
            if not names[role] or (role == "GUIDE" and suffix == "-Background") then error("Unknown role: " .. tostring(role)) end
            return "UI-LFG-RoleIcon-" .. names[role] .. (suffix == "" and disabled and "-Disabled" or suffix)
        end
        defs[path .. "Enum"] = function(role, disabled)
            local roles, key = _G.Enum.LFGRole
            if role == roles.Tank then key = "TANK"
            elseif role == roles.Healer then key = "HEALER"
            elseif role == roles.Damage then key = "DAMAGER"
            elseif role == _G.Constants.LFG_ROLEConstants.LFG_ROLE_NO_ROLE then key = "GUIDE"
            else soft("Unknown role: " .. tostring(role)); return end
            if path == "TextureUtil.GetSmallIconForRole" then return _G.TextureUtil.GetSmallIconForRole(key) end
            return _G[path](key, disabled)
        end
    end
end

-- SharedXMLBase/AnchorUtil.lua. Flow layout applies only on Forever.
local function layoutHelpers(defs, era)
    local g, a = _G, {}
    function a.VerticalLayout(frames, anchor, padding)
        if frames[1] then anchor:SetPoint(frames[1], true) end
        for i = 2, #frames do
            frames[i]:ClearAllPoints()
            frames[i]:SetPoint("TOPLEFT", frames[i-1], "BOTTOMLEFT", 0, -(padding or 0))
        end
    end
    local function fill(frames, make, count, anchor, layout)
        while #frames < count do
            local f = make(#frames + 1)
            if not f then break end
            frames[#frames + 1] = f
        end
        g.AnchorUtil.GridLayout(frames, anchor, layout)
        return frames
    end
    function a.GridLayoutFactoryByCount(make, count, anchor, layout)
        if count > 0 then return fill({}, make, count, anchor, layout) end
    end
    local function fit(space, size, gap)
        space = space and space ~= 0 and g.Round(space) or math.huge
        size = g.Round(size) + (gap or 0)
        local count = floor((space + (gap or 0)) / size)
        return count, gap or (count <= 1 and 0 or (space - count * size) / (count - 1))
    end
    function a.GridLayoutFactory(make, anchor, width, height, direction, dx, dy)
        local first = make(1)
        if not first then return end
        local cols, x = fit(width, first:GetWidth(), dx)
        local rows, y = fit(height, first:GetHeight(), dy)
        fill({ first }, make, cols * rows, anchor, g.AnchorUtil.CreateGridLayout(direction, cols, x, y))
    end
    function a.GetRelativeToAttributeStrings(target, relative, force)
        if not relative or target:GetParent() == relative then
            if force then return "relativeKey", "$parent" end
            return
        end
        local name, other = target:GetDebugName(), relative:GetDebugName()
        local prefix = name == other and name or ""
        for i = 1, math.min(#name, #other) do
            if name:byte(i) ~= other:byte(i) then prefix = name:sub(1, i-1); break end
        end
        local _, last = other:find(prefix)
        if not last then return "relativeTo", other end
        local key = other:find(".", 1, true)
        return key and "relativeKey" or "relativeTo", (key and "$parent." or "$parent") .. other:sub(last + 1)
    end
    function a.AdjustPointByName(region, name, dx, dy)
        local p, parent, q, x, y = region:GetPointByName(name)
        region:SetPoint(p, parent, q, x + dx, y + dy)
    end
    function a.SetMirroredTexCoordAlongHorizontalAxis(t, x1,y1,x2,y2,x3,y3,x4,y4)
        t:SetTexCoord(x3,y3,x4,y4,x1,y1,x2,y2)
    end
    function a.SetMirroredTexCoordAlongVerticalAxis(t, x1,y1,x2,y2,x3,y3,x4,y4)
        t:SetTexCoord(x2,y2,x1,y1,x4,y4,x3,y3)
    end
    for _, axis in ipairs({ "HorizontalAxis", "VerticalAxis" }) do
        local horizontal = axis == "HorizontalAxis"
        local function mirror(point)
            if not point then return point end
            local first, second = horizontal and "LEFT" or "TOP", horizontal and "RIGHT" or "BOTTOM"
            if point:find(first) then return (point:gsub(first, second)) end
            return (point:gsub(second, first))
        end
        a["SetMirroredPointAlong" .. axis] = function(region, point, relative, relPoint, x, y)
            region:SetPoint(mirror(point), relative, mirror(relPoint), horizontal and -x or x, horizontal and y or -y)
        end
        a["MirrorRegionsAlong" .. axis] = function(descriptions)
            local set = g.AnchorUtil["SetMirroredPointAlong" .. axis]
            for _, desc in ipairs(descriptions) do
                local region, points = desc.region, {}
                for i = 1, region:GetNumPoints() do
                    local record = { region:GetPoint(i) }
                    points[record[1]] = record
                end
                for name, record in pairs(points) do
                    set(region, unpack(record))
                    if not points[mirror(name)] then region:ClearPoint(name) end
                end
                if desc.mirrorUV then g.AnchorUtil["SetMirroredTexCoordAlong" .. axis](region, region:GetTexCoord()) end
            end
        end
    end
    function a.PrintAnchorGraph(root)
        local lines, visited = {}, {}
        local function visit(frame, indent)
            if frame.GetWindowSize or visited[frame] then return end
            visited[frame] = true
            local color = frame:IsRectValid() and g.GREEN_FONT_COLOR or g.RED_FONT_COLOR
            local w,h = frame:GetSize()
            local ew,eh = frame:GetSize(true)
            local size = " calculated size <%.2f, %.2f> explicit size <%.2f, %.2f> points <%d>, scale <%.2f> effective scale <%.2f>"
            lines[#lines+1] = indent .. color:WrapTextInColorCode(frame:GetDebugName() .. size:format(w,h,ew,eh,frame:GetNumPoints(),frame:GetScale(),frame:GetEffectiveScale()))
            for i = 1, frame:GetNumPoints() do
                local p, rel, q, x, y = frame:GetPoint(i)
                local text = ("Anchor%d %s to %s at %s offset <%.2f, %.2f>"):format(i, p, rel and rel:GetDebugName() or "?", q, x, y)
                lines[#lines+1] = indent .. g.LIGHTGRAY_FONT_COLOR:WrapTextInColorCode(text)
                if rel then visit(rel, indent .. "      ") end
            end
        end
        visit(root, "      ")
        g.C_Log.LogMessage(table.concat(lines, "\n"))
    end
    for key, fn in pairs(a) do defs["AnchorUtil." .. key] = fn end
    if era then return end
    local flow = {}
    function flow:Init() self:ResetOptions() end
    function flow:ResetOptions()
        self.layoutAxis, self.anchorPoint, self.maximumLineSize = 0, "TOPLEFT", math.huge
        self.horizontalGrowthDirection, self.verticalGrowthDirection = 1, -1
        self.paddingLeft, self.paddingRight, self.paddingTop, self.paddingBottom = 0, 0, 0, 0
    end
    for name, field in pairs({ LayoutAxis = "layoutAxis", AnchorPoint = "anchorPoint", MaximumLineSize = "maximumLineSize" }) do
        flow["Get" .. name] = function(self) return self[field] end
        flow["Set" .. name] = function(self, value)
            if self[field] == value then return false end
            self[field] = value
            return true
        end
    end
    function flow:GetHorizontalGrowthDirection() return self.horizontalGrowthDirection end
    function flow:GetVerticalGrowthDirection() return self.verticalGrowthDirection end
    function flow:GetGrowthDirection() return self.horizontalGrowthDirection, self.verticalGrowthDirection end
    function flow:SetGrowthDirection(x, y)
        if self.horizontalGrowthDirection == x and self.verticalGrowthDirection == y then return false end
        self.horizontalGrowthDirection, self.verticalGrowthDirection = x, y
        return true
    end
    function flow:GetPadding() return self.paddingLeft, self.paddingRight, self.paddingTop, self.paddingBottom end
    function flow:SetPadding(l,r,t,b)
        if self.paddingLeft == l and self.paddingRight == r and self.paddingTop == t and self.paddingBottom == b then return false end
        self.paddingLeft, self.paddingRight, self.paddingTop, self.paddingBottom = l,r,t,b
        return true
    end
    function flow:GetMaximumLineSizeForLine() return self:GetMaximumLineSize() end
    function flow:GetElementSize(_, element) return element:GetSize() end
    function flow:ApplyElementLayout(container, element, point, x, y)
        element:ClearAllPoints()
        element:SetPoint(point, container, point, x, y)
    end
    function flow:OnLayoutComplete(container, width, height) container:SetSize(width, height) end
    function flow:Apply(container, groups) g.AnchorUtil.ApplyFlowLayout(container, groups, self) end
    defs["AnchorUtil.CreateFlowLayout"] = function() return g.CreateAndInitFromMixin(g.AnchorUtil.FlowLayoutMixin) end
    defs["AnchorUtil.ApplyFlowLayout"] = function(container, groups, layout)
        local vertical, point = layout:GetLayoutAxis() == g.AnchorUtil.FlowLayoutAxis.Vertical, layout:GetAnchorPoint()
        local dx, dy = layout:GetHorizontalGrowthDirection(), layout:GetVerticalGrowthDirection()
        local l,r,t,b = layout:GetPadding()
        if dx ~= 1 then l,r = r,l end
        if dy ~= -1 then t,b = b,t end
        if vertical then l,r,t,b,dx,dy = t,b,l,r,dy,dx end
        -- Work in distance along a line and distance between lines. Rotate back only for callbacks.
        local main, cross, line, used, high, offset, any = l+r, t+b, 1, 0, 0, t*dy, false
        local cursor = l*dx
        local function wrap(gap)
            offset, line, used, high = offset + (high + gap)*dy, line + 1, 0, 0
            cursor = l*dx
        end
        for _, group in ipairs(groups) do
            local elements = type(group.elements) == "function" and group.elements() or group.elements
            local gap, spacing = group.elementSpacing or 0, group.lineSpacing or 0
            local extra = group.groupSpacing or 0
            if any and #elements > 0 then
                if group.forceNewLine then wrap(group.groupLineSpacing or spacing)
                elseif extra > 0 then
                    local limit = layout:GetMaximumLineSizeForLine(container, line, group)
                    if used > 0 and used + extra > limit then wrap(group.groupLineSpacing or spacing)
                    else used, cursor = used + extra, cursor + extra*dx end
                end
            end
            for _, e in ipairs(elements) do
                local w,h = layout:GetElementSize(container, e, group)
                local length, breadth = vertical and h or w, vertical and w or h
                local limit = layout:GetMaximumLineSizeForLine(container, line, group)
                if used > 0 and used + length > limit then wrap(spacing) end
                local x, y = cursor, offset
                if vertical then x,y = y,x end
                layout:ApplyElementLayout(container, e, point, x, y, w, h)
                cursor = cursor + (length + gap)*dx
                used, high, any = math.max(0, used) + length + gap, math.max(high, breadth), true
                main = math.max(main, l + used - gap + r)
                cross = math.max(cross, math.abs(offset) + breadth + b)
            end
        end
        if vertical then main, cross = cross, main end
        layout:OnLayoutComplete(container, math.max(1, main), math.max(1, cross), any, any and line or 0)
    end
    for key, fn in pairs(flow) do defs["AnchorUtil.FlowLayoutMixin." .. key] = fn end
end

-- SharedXML/NineSlice.lua and Classic and Mainline NineSliceLayouts.lua.
local function nineSliceLayouts(defs, era, pieces)
    local g, n = _G, {}
    local setup = {
        { point="TOPLEFT" }, { point="TOPRIGHT", mirrorHorizontal=true },
        { point="BOTTOMLEFT", mirrorVertical=true }, { point="BOTTOMRIGHT", mirrorVertical=true, mirrorHorizontal=true },
        { point="TOPLEFT", relativePoint="TOPRIGHT", relativePieces={pieces[1],pieces[2]}, tileHorizontal=true },
        { point="BOTTOMLEFT", relativePoint="BOTTOMRIGHT", relativePieces={pieces[3],pieces[4]}, tileHorizontal=true, mirrorVertical=true },
        { point="TOPLEFT", relativePoint="BOTTOMLEFT", relativePieces={pieces[1],pieces[3]}, tileVertical=true },
        { point="TOPRIGHT", relativePoint="BOTTOMRIGHT", relativePieces={pieces[2],pieces[4]}, tileVertical=true, mirrorHorizontal=true },
        {},
    }
    for index, name in ipairs(pieces) do setup[index].pieceName = name end
    defs.GetFinalNameFromTextureKit = function(fmt, kit)
        if type(kit) == "table" then return fmt:format(unpack(kit)) end
        return fmt:format(kit)
    end
    function n.GetLayout(name) return g.NineSliceLayouts[name] end
    function n.AddLayout(name, row) g.NineSliceLayouts[name] = row end
    function n.ApplyLayoutByName(panel, name, kit)
        return g.NineSliceUtil.ApplyLayout(panel, g.NineSliceUtil.GetLayout(name), kit)
    end
    for _, prefix in ipairs({ "Unique", "Identical" }) do
        n["Apply" .. prefix .. "CornersLayout"] = function(panel, kit)
            g.NineSliceUtil.ApplyLayout(panel, g.NineSliceLayouts[prefix .. "CornersLayout"], kit)
        end
    end
    local function piece(panel, name)
        local t = call(panel, "GetNineSlicePiece", name) or panel[name]
        if t then return t, true end
        t = panel:CreateTexture()
        panel[name] = t
        return t, false
    end
    function n.HideLayout(panel) for _, name in ipairs(pieces) do piece(panel, name):Hide() end end
    function n.ShowLayout(panel) for _, name in ipairs(pieces) do piece(panel, name):Show() end end
    function n.SetLayoutShown(panel, show)
        if show then g.NineSliceUtil.ShowLayout(panel) else g.NineSliceUtil.HideLayout(panel) end
    end
    local function anchor(panel, t, spec, row)
        t:ClearAllPoints()
        if spec.point and not spec.relativePieces then
            t:SetPoint(row.point or spec.point, panel, row.relativePoint or spec.point, row.x, row.y)
            return
        end
        local layout = g.NineSliceUtil.GetLayout(panel.layoutType) or {}
        if spec.relativePieces then
            local p, q = spec.point, spec.relativePoint
            if layout.threeSliceVertical or layout.threeSliceHorizontal then
                t:SetPoint(p, panel, p, row.x, row.y)
                t:SetPoint(q, panel, q, row.x1, row.y1)
            else
                t:SetPoint(p, piece(panel, spec.relativePieces[1]), q, row.x, row.y)
                t:SetPoint(q, piece(panel, spec.relativePieces[2]), p, row.x1, row.y1)
            end
        else
            local first, last, start, finish = pieces[1], pieces[4], "BOTTOMRIGHT", "TOPLEFT"
            if layout.threeSliceVertical then first,last,start,finish = "TopEdge","BottomEdge","BOTTOMLEFT","TOPRIGHT"
            elseif layout.threeSliceHorizontal then first,last,start,finish = "LeftEdge","RightEdge","TOPRIGHT","BOTTOMLEFT" end
            t:SetPoint("TOPLEFT", piece(panel, first), start, row.x, row.y)
            t:SetPoint("BOTTOMRIGHT", piece(panel, last), finish, row.x1, row.y1)
        end
    end
    function n.ApplyLayout(panel, layout, kit)
        if type(panel) ~= "table" or type(panel.CreateTexture) ~= "function" then return end
        if type(layout) ~= "table" then
            for _, name in ipairs(pieces) do piece(panel, name) end
            return
        end
        for _, spec in ipairs(setup) do
            local row = layout[spec.pieceName]
            if row then
                local t, exists = piece(panel, spec.pieceName)
                if not exists then t:SetDrawLayer(panel.layoutTextureLayer or row.layer or "BORDER", panel.layoutTextureSubLevel or row.subLevel) end
                anchor(panel, t, spec, row)
                if layout.setupPieceVisualsFunction then
                    layout.setupPieceVisualsFunction(panel, t, spec, row, kit, layout)
                else
                    local mirror = row.mirrorLayout
                    if mirror == nil then mirror = layout.mirrorLayout end
                    local x, y = mirror and spec.mirrorHorizontal and 1 or 0, mirror and spec.mirrorVertical and 1 or 0
                    t:SetTexCoord(x, 1-x, y, 1-y)
                    local atlas = row.atlas and g.GetFinalNameFromTextureKit(row.atlas, kit)
                    local info = atlas and g.C_Texture.GetAtlasInfo(atlas)
                    t:SetHorizTile(info and info.tilesHorizontally or false)
                    t:SetVertTile(info and info.tilesVertically or false)
                    if info then t:SetAtlas(atlas, true) end
                end
            end
        end
        if layout.disableSharpening then g.NineSliceUtil.DisableSharpening(panel) end
    end
    if not era then
        function n.UpdateCornerCropping(panel, height)
            local slice = panel and panel.NineSlice
            if not slice or not height then return end
            local key = call(slice, "GetFrameLayoutType") or slice.layoutType or panel.layoutType
            local layout = key and g.NineSliceUtil.GetLayout(key)
            if not layout or not layout.TopLeftCorner or not layout.BottomLeftCorner or not layout.BottomRightCorner then return end
            local top, bottom = layout.TopLeftCorner, layout.BottomLeftCorner
            local a, b = g.C_Texture.GetAtlasInfo(top.atlas), g.C_Texture.GetAtlasInfo(bottom.atlas)
            if not a or not b then return end
            local overlap = a.height + b.height - height - (top.y or 0) + (bottom.y or 0)
            for _, name in ipairs({ "BottomLeftCorner", "BottomRightCorner" }) do
                local t, atlas = slice[name], layout[name].atlas
                local info = t and atlas and g.C_Texture.GetAtlasInfo(atlas)
                if info and (info.file or info.filename) then
                    local crop = math.max(0, math.min(overlap, info.height))
                    local v = info.topTexCoord + crop / info.height * (info.bottomTexCoord - info.topTexCoord)
                    t:SetTexture(info.file or info.filename)
                    t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, v, info.bottomTexCoord)
                    t:SetSize(info.width, info.height - crop)
                end
            end
        end
    end
    for key, fn in pairs(n) do defs["NineSliceUtil." .. key] = fn end
end

-- Blizzard_MapCanvas/MapCanvas_PinFrameLevelsManager.lua. Levels below the default grow down.
local function mapFrameLevels(defs)
    local base, top = "PIN_FRAME_LEVEL_DEFAULT", "PIN_FRAME_LEVEL_TOPMOST"
    local levels = {}
    function levels:Initialize()
        if self.definitions then return end
        self.minLevel, self.maxLevel = 2000, 2000
        self.topMostDefinition = { startLevel = 2000, range = 1 }
        self.definitions = { [base] = self.topMostDefinition }
    end
    local function resolve(self, name)
        local row = self.definitions[name] or self.definitions[base]
        return self.definitions[row.overrideType] or row
    end
    function levels:GetFrameLevelStart(name) return resolve(self,name).startLevel end
    function levels:GetFrameLevelRange(name) return resolve(self,name).range end
    function levels:GetValidFrameLevel(name, index)
        local row = name == top and self.topMostDefinition or resolve(self,name)
        return row.startLevel + math.max(1, math.min(index or 1, row.range)) - 1
    end
    function levels:ValidateContiguous()
        local cursor = self.minLevel
        while cursor < self.maxLevel do
            local row
            for _, r in pairs(self.definitions) do if r.startLevel == cursor then row = r; break end end
            if not row or row.range <= 0 then return false end
            cursor = cursor + row.range
        end
        return true
    end
    function levels:AddDefinition(name, count, start, modifier)
        local high = start > self:GetFrameLevelStart(base)
        if high then
            if self.maxLevel + count > 9000 then return false end
            self.maxLevel = self.maxLevel + count
        else
            if self.minLevel < count then return false end
            self.minLevel = self.minLevel - count
        end
        local direction = high and 1 or -1
        for _, row in pairs(self.definitions) do
            if (row.startLevel - start - modifier) * direction > 0 then row.startLevel = row.startLevel + direction * count end
        end
        self.definitions[name] = { startLevel = start, range = count }
        if start > self.topMostDefinition.startLevel then self.topMostDefinition = self.definitions[name] end
        return true
    end
    function levels:AddFrameLevel(name, count)
        if self.definitions[name] or name == top then return false end
        return self:AddDefinition(name, count or 1, self.maxLevel + 1, 0)
    end
    function levels:InsertFrameLevelAbove(name, other, count)
        local row = self.definitions[other]
        if not row or self.definitions[name] or name == top then return false end
        count = count or 1
        local start = row.startLevel + row.range
        if row.startLevel < self:GetFrameLevelStart(base) then
            return self:AddDefinition(name, count, start - count, count - row.range + 1)
        end
        return self:AddDefinition(name, count, start, -1)
    end
    function levels:InsertFrameLevelBelow(name, other, count)
        local row = self.definitions[other]
        if not row or self.definitions[name] or name == top then return false end
        count = count or 1
        if row.startLevel <= self:GetFrameLevelStart(base) then return self:AddDefinition(name, count, row.startLevel - count, count) end
        return self:AddDefinition(name, count, row.startLevel, -1)
    end
    function levels:SetOverride(name, other)
        local row = self.definitions[name]
        if not row or not self.definitions[other] or row.overrideType == other then return false end
        row.overrideType = other
        return true
    end
    function levels:ClearOverride(name)
        local row = self.definitions[name]
        if not row or not row.overrideType then return false end
        row.overrideType = nil
        return true
    end
    for key, fn in pairs(levels) do defs["MapCanvasPinFrameLevelsManagerMixin." .. key] = fn end
end

-- SharedXMLBase/TaggableObject.lua packs 31 tags in each bank.
local function mapTags(defs)
    local tags = {}
    local function bank(tag)
        local i = floor(tag / 31)
        return i, bit.lshift(1, tag - 31*i)
    end
    function tags:AddTag(tag)
        self.tags = self.tags or {}
        local i, mask = bank(tag)
        self.tags[i] = bit.bor(self.tags[i] or 0, mask)
    end
    function tags:RemoveTag(tag)
        if not self.tags then return end
        local i, mask = bank(tag)
        if self.tags[i] then self.tags[i] = bit.band(self.tags[i], bit.bnot(mask)) end
    end
    function tags:RemoveAllTags() self.tags = nil end
    function tags:MatchesTag(tag)
        if not self.tags then return false end
        local i, mask = bank(tag)
        return bit.band(self.tags[i] or 0, mask) == mask
    end
    function tags:MatchesAnyTag(...)
        for i = 1, select("#", ...) do if tags.MatchesTag(self, select(i,...)) then return true end end
        return false
    end
    function tags:MatchesAllTags(...)
        if not self.tags then return false end
        for i = 1, select("#", ...) do if not tags.MatchesTag(self, select(i,...)) then return false end end
        return true
    end
    for key, fn in pairs(tags) do
        defs["TaggableObjectMixin." .. key], defs["MapCanvasPinMixin." .. key] = fn, fn
    end
end

-- MapCanvas_DataProviderBase.lua declares these extension points with empty bodies.
local function mapExtensionPoint() end
local function mapPins(defs, env, era)
    local g, m, pin, provider = _G, env.frames9.WorldMapFrame, {}, {}
    mapFrameLevels(defs)
    mapTags(defs)
    for _, name in ipairs({ "OnMapInsetSizeChanged", "OnMapInsetMouseEnter", "OnMapInsetMouseLeave", "OnCanvasPanChanged", "OnCanvasSizeChanged" }) do
        pin[name], provider[name] = mapExtensionPoint, mapExtensionPoint
    end
    for _, name in ipairs({ "RemoveAllData", "RefreshAllData", "OnShow", "OnHide", "OnCanvasScaleChanged", "OnEvent", "OnGlobalAlphaChanged" }) do
        provider[name] = mapExtensionPoint
    end
    for _, name in ipairs({ "OnLoad", "OnAcquired", "OnMouseEnter", "OnMouseLeave" }) do pin[name] = mapExtensionPoint end
    function pin:SetNudgeTargetFactor(v) self.nudgeTargetFactor = v end
    function pin:GetNudgeTargetFactor() return self.nudgeTargetFactor or 0 end
    function pin:SetNudgeSourceRadius(v) self.nudgeSourceRadius = v end
    function pin:GetNudgeSourceRadius() return self.nudgeSourceRadius or 0 end
    function pin:SetNudgeSourceMagnitude(low, high) self.nudgeSourceZoomedOutMagnitude, self.nudgeSourceZoomedInMagnitude = low, high end
    function pin:GetNudgeSourceZoomedOutMagnitude() return self.nudgeSourceZoomedOutMagnitude end
    function pin:GetNudgeSourceZoomedInMagnitude() return self.nudgeSourceZoomedInMagnitude end
    function pin:SetNudgeZoomedInFactor(v) self.zoomedInNudge = v end
    function pin:SetNudgeZoomedOutFactor(v) self.zoomedOutNudge = v end
    function pin:GetZoomedInNudgeFactor() return self.zoomedInNudge or 0 end
    function pin:GetZoomedOutNudgeFactor() return self.zoomedOutNudge or 0 end
    function pin:IgnoresNudging() return self.insetIndex or (self:GetNudgeSourceRadius() == 0 and self:GetNudgeTargetFactor() == 0) end
    function pin:GetNudgeVector() return self.nudgeVectorX, self.nudgeVectorY end
    function pin:GetNudgeSourcePinZoomedOutNudgeFactor() return self.nudgeSourcePinZoomedOutNudgeFactor or 0 end
    function pin:GetNudgeSourcePinZoomedInNudgeFactor() return self.nudgeSourcePinZoomedInNudgeFactor or 0 end
    function pin:SetNudgeVector(low, high, x, y)
        self.nudgeSourcePinZoomedOutNudgeFactor, self.nudgeSourcePinZoomedInNudgeFactor = low, high
        self.nudgeVectorX, self.nudgeVectorY = x, y
        self:ApplyCurrentPosition()
    end
    function pin:GetNudgeFactor() return self.nudgeFactor or 0 end
    function pin:SetNudgeFactor(v) self.nudgeFactor = v; self:ApplyCurrentPosition() end
    function pin:GetNudgeZoomFactor()
        local z = self:GetMap():GetCanvasZoomPercent()
        return g.Lerp(self:GetZoomedOutNudgeFactor(), self:GetZoomedInNudgeFactor(), z)
            * g.Lerp(self:GetNudgeSourcePinZoomedOutNudgeFactor(), self:GetNudgeSourcePinZoomedInNudgeFactor(), z)
    end
    function pin:ClearNudgeSettings()
        self.nudgeTargetFactor, self.nudgeSourceRadius = nil, nil
        self.nudgeSourceZoomedOutMagnitude, self.nudgeSourceZoomedInMagnitude = nil, nil
        self.zoomedInNudge, self.zoomedOutNudge = nil, nil
    end
    function pin:UseFrameLevelType(name, index) self.pinFrameLevelType, self.pinFrameLevelIndex = name, index end
    function pin:UseFrameLevelTypeFromRangeTop(name, index)
        local n = self:GetMap():GetPinFrameLevelsManager():GetFrameLevelRange(name)
        self.pinFrameLevelType, self.pinFrameLevelIndex = name, n - (index or 1) + 1
    end
    function pin:GetFrameLevelType() return self.pinFrameLevelType or "PIN_FRAME_LEVEL_DEFAULT" end
    function pin:ApplyFrameLevel()
        local level = self:GetMap():GetPinFrameLevelsManager():GetValidFrameLevel(self.pinFrameLevelType, self.pinFrameLevelIndex)
        self:SetFrameLevel(level)
        if not era and self.widgetContainer then self.widgetContainer:SetFrameLevel(level-10) end
    end
    -- Both client versions accept a Y offset but only add the X offset.
    for _, name in ipairs({ "PanTo", "PanAndZoomTo" }) do
        pin[name] = function(self, dx)
            local x, y = self:GetGlobalPosition()
            local map = self:GetMap()
            map[name](map, x + (dx or 0), y or 0)
        end
    end
    function m:GetPinFrameLevelsManager()
        if not self.pinFrameLevelsManager or not self.pinFrameLevelsManager.GetValidFrameLevel then
            self.pinFrameLevelsManager = g.CreateFromMixins(g.MapCanvasPinFrameLevelsManagerMixin)
            self.pinFrameLevelsManager:Initialize()
        end
        return self.pinFrameLevelsManager
    end
    function m:PanTo(x,y) self.ScrollContainer:SetPanTarget(x,y) end
    function m:PanAndZoomTo(x,y) self.ScrollContainer:SetPanTarget(x,y); self.ScrollContainer:ZoomIn() end
    defs["MapCanvasScrollControllerMixin.SetPanTarget"] = function(sc, x, y) sc.targetScrollX, sc.targetScrollY = x, y end
    local after = env.after9
    env.after9 = function()
        after()
        local map = g.WorldMapFrame
        local sc = map and map.ScrollContainer
        if sc then
            sc.SetPanTarget = defs["MapCanvasScrollControllerMixin.SetPanTarget"]
            function sc:ZoomIn()
                local scale, levels, current = map:GetCanvasScale(), self.zoomLevels or {}, 1
                for i, level in ipairs(levels) do if level.scale > scale then break end; current = i end
                local nextLevel = levels[current+1] or levels[current]
                if nextLevel and nextLevel.scale > scale then
                    self.targetScale, self.zoomTarget = nextLevel.scale, nextLevel.scale
                    if self.shouldZoomInstantly then self.currentScale = self.targetScale end
                end
            end
        end
    end
    if era then
        pin.OnReleased, pin.OnClick, pin.OnMouseDown, pin.OnMouseUp = mapExtensionPoint, mapExtensionPoint, mapExtensionPoint, mapExtensionPoint
    else
        -- Blizzard_MapCanvasSecureUtil: priority and stopping behavior, without secure execution.
        defs["MapCanvasSecureUtil.CreateHandlerRegistry"] = function()
            local handlers, registry = {}, {}
            function registry:AddHandler(fn, priority)
                handlers[#handlers+1] = { handler=fn, priority=priority or 0 }
                table.sort(handlers, function(a,b) return a.priority > b.priority end)
            end
            function registry:FindHandler(fn, priority)
                for i, row in ipairs(handlers) do
                    if row.handler == fn and (not priority or row.priority == priority) then return i end
                end
            end
            function registry:RemoveHandler(fn, priority)
                local i = self:FindHandler(fn, priority)
                if i then table.remove(handlers, i) end
            end
            function registry:InvokeHandlers(...)
                for _, row in ipairs(handlers) do
                    local result = g.SafePack(row.handler(...))
                    if result[1] then return true, g.SafeUnpack(result) end
                end
                return false
            end
            return registry
        end
        local function handlers(map)
            if not map.globalPinMouseActionHandlers then map.globalPinMouseActionHandlers = g.MapCanvasSecureUtil.CreateHandlerRegistry() end
            return map.globalPinMouseActionHandlers
        end
        function m:AddGlobalPinMouseActionHandler(fn, priority) handlers(self):AddHandler(fn, priority) end
        function m:RemoveGlobalPinMouseActionHandler(fn, priority) handlers(self):RemoveHandler(fn, priority) end
        function m:ProcessGlobalPinMouseActionHandlers(action, button)
            local success, stop = handlers(self):InvokeHandlers(self, action, button)
            return success, stop
        end
        function provider:HandleMouseAction(button, action)
            return not self:GetMap():ProcessGlobalPinOverrideMouseHandlers(button, action)
        end
        function pin:OnReleased()
            if self.widgetContainer then self.widgetContainer:UnregisterForWidgetSet() end
            self:RemoveAllTags()
        end
        function pin:AddIconWidgets()
            if not self.iconWidgetSet then
                if self.widgetContainer then self.widgetContainer:UnregisterForWidgetSet() end
                return
            end
            if not self.widgetContainer then
                local frame = g.CreateFrame("Frame", nil, self, "UIWidgetContainerTemplate")
                frame.forceWidgetSetLayoutDirection = g.Enum.UIWidgetSetLayoutDirection.Overlap
                frame:SetPoint("CENTER", self, "CENTER", 0, 0)
                self.widgetContainer = frame
                self.widgetAnimationTexture = self.widgetAnimationTexture or self.Texture
            end
            self.widgetContainer:RegisterForWidgetSet(self.iconWidgetSet)
        end
        for action, method in pairs({ Click="OnClick", Down="OnMouseDown", Up="OnMouseUp" }) do
            pin[method] = function(self, ...)
                local map = self:GetMap()
                if map and map:ProcessGlobalPinMouseActionHandlers(g.MapCanvasMixin.MouseAction[action], ...) then return end
                if not map and action == "Down" then
                    self:ReportPinError("Invalid map for pin (level [%s]) where last map used was [%s]", tostring(self:GetFrameLevelType()), tostring(self:GetLastDisplayMap()))
                end
                call(self, "OnMouse" .. action .. "Action", ...)
            end
        end
        function pin:ReportPinError(fmt, ...)
            if g.ProcessExceptionClient then
                local message = fmt:format(...)
                g.ProcessExceptionClient(message, message, 1)
            end
        end
        function pin:GetDisplayName() g.assertsafe(false) end
        function pin:DisableInheritedMotionScriptsWarning() return false end
        function pin:ShouldMouseButtonBePassthrough(button) return button == "RightButton" end
        function pin:CheckMouseButtonPassthrough(...)
            self:SetPassThroughButtons()
            local allowed = {}
            for i = 1, select("#", ...) do
                local button = select(i, ...)
                if self:ShouldMouseButtonBePassthrough(button) then allowed[#allowed+1] = button end
            end
            self:SetPassThroughButtons(unpack(allowed))
        end
        function pin:GetHighlightType() return g.MapPinHighlightType.None end
        function pin:GetHighlightAnimType() return g.MapPinHighlightAnimType.ExpandAndFade end
        function pin:GetDebugInspectionSystem() return "MapCanvasPin" end
        function pin:IsPinSuppressor() return false end
        function pin:IsSuppressed() return self.pinSuppressor ~= nil end
        function pin:SetSuppressed(source) self.pinSuppressor = source; self:SetShown(source == nil) end
        function pin:ClearSuppression() self:SetSuppressed(nil) end
        function pin:GetPinSuppressor() return self.pinSuppressor end
        function provider:GetPingTargetPin(key, id)
            for candidate in self:GetMap():EnumeratePinsByTemplate(self:GetPinTemplate()) do
                if candidate[key] == id then return candidate end
            end
        end
        function provider:PingPin(key, id, level, loops)
            if self.pingPin then self.pingPin:Stop() end
            local target = provider.GetPingTargetPin(self, key, id)
            if not target then return false end
            if not self.pingPin then
                self.pingPin = self:GetMap():AcquirePin("MapPinPingTemplate")
                self.pingPin.dataProvider = self
                self.pingPin:UseFrameLevelType(level)
            end
            self.pingPin:SetNumLoops(loops or 1)
            self.pingPin:SetID(key, id)
            self.pingPin:PlayAt(target:GetPosition())
            return true
        end
        function provider:UpdatePing()
            if not self.pingPin or not self.pingPin:IsActive() then return end
            local target = self:GetPingTargetPin(self.pingPin:GetID())
            if target then self.pingPin:PlayAt(target:GetPosition()) else self.pingPin:Stop() end
        end
        -- Blizzard_SharedMapDataProviders/SharedMapPoiTemplates.lua.
        local ping = {}
        function ping:OnLoad() self:SetScalingLimits(1,.65,.65); self.numLoops = 1 end
        function ping:SetNumLoops(n) self.numLoops = n end
        function ping:SetID(key, id) self.idKey, self.id = key, id end
        function ping:GetID() return self.idKey, self.id end
        function ping:PlayAt(x,y)
            if not x or not y then self:Stop(); return end
            self:Show()
            self:SetPosition(x,y)
            self.currentLoop = self.numLoops
            self:PlayLoop()
        end
        function ping:PlayLoop()
            self.currentLoop = self.currentLoop - 1
            self.DriverAnimation:Play()
            self.ScaleAnimation:Play()
        end
        function ping:HasLoopsLeft() return self.currentLoop > 0 end
        function ping:Stop()
            self.currentLoop = 0
            self.DriverAnimation:Stop()
            self.ScaleAnimation:Stop()
            self:Clear()
        end
        function ping:Clear() self:Hide(); self.idKey, self.id = nil, nil end
        function ping:IsActive() return self.id ~= nil end
        defs["MapPinPingDriverAnimationMixin.OnFinished"] = function(self)
            local p = self:GetParent()
            p.ScaleAnimation:Stop()
            if p:HasLoopsLeft() then p:PlayLoop() else p:Clear() end
        end
        for k, fn in pairs(ping) do defs["MapPinPingMixin." .. k] = fn end
        -- The ping inherits all remaining pin methods after source and packaged callbacks bind.
        local setup = env.after9
        env.after9 = function()
            setup()
            local st, mixin = env.st, g.MapPinPingMixin
            if not mixin then return end
            for key, fn in pairs(g.MapCanvasPinMixin or {}) do
                local path, parent = "MapPinPingMixin." .. key, "MapCanvasPinMixin." .. key
                if st.generated[path] and mixin[key] == st.generated[path] and st.installedFrom[parent] then
                    mixin[key], st.installedFrom[path] = fn, st.installedFrom[parent]
                end
            end
        end
    end
    for _, name in ipairs({ "GetPinFrameLevelsManager", "PanTo", "PanAndZoomTo", "ApplyPinPosition",
        "AddGlobalPinMouseActionHandler", "RemoveGlobalPinMouseActionHandler", "ProcessGlobalPinMouseActionHandlers" }) do
        defs["MapCanvasMixin." .. name] = m[name]
    end
    for key, fn in pairs(pin) do defs["MapCanvasPinMixin." .. key] = fn end
    for key, fn in pairs(provider) do defs["MapCanvasDataProviderMixin." .. key] = fn end
end

-- Blizzard_ChatFrameBase/Shared/ChatFrame.lua and Classic, Mainline and Camelot/ChatFrameOverrides.lua.
local function chatFrameMethods(defs, env, era)
    local g, m, writers = _G, {}, {}
    -- Shared/HistoryKeeper.lua. IDs group case-insensitive keys, but lookup keeps the original spelling.
    local ids, history = {}, {}
    defs.ChatHistory_GetToken = function(kind, target, sender)
        return string.lower(kind) .. ";;" .. string.lower(target or "") .. ";;" .. string.lower(sender or "")
    end
    defs.ChatHistory_GetAccessID = function(kind, target, sender)
        local token = g.ChatHistory_GetToken(kind, target, sender)
        if not ids[token] then
            history[#history + 1] = { kind, target, sender }
            ids[token] = #history
        end
        return ids[token]
    end
    defs.ChatHistory_GetChatType = function(id)
        local row = history[id] or {}
        return row[1], row[2], row[3]
    end
    defs.ChatHistory_GetAllAccessIDsByChanSender = function(sender)
        local matches = {}
        for id, row in ipairs(history) do
            if row[3] and string.lower(row[3]) == string.lower(sender) then matches[#matches + 1] = id end
        end
        return matches
    end
    -- Classic and Mainline/FloatingChatFrame.lua. Popouts suppress either the line or the flash.
    defs.FCFManager_GetChatTarget = function(group, player, channel)
        if group == "CHANNEL" then return tostring(channel) end
        if group == "WHISPER" or group == "BN_WHISPER" then
            return player:sub(1, 2) == "|K" and player or player:upper()
        end
        return nil
    end
    local function token(kind, target)
        return kind:lower() .. (target and ";;" .. string.lower(target) or "")
    end
    local function suppress(mode)
        return function(frame, kind, target)
            if frame.chatType and token(frame.chatType, frame.chatTarget) == token(kind, target) then return false end
            return (kind == "WHISPER" or kind == "BN_WHISPER") and g.GetCVar("whisperMode") == mode
        end
    end
    defs.FCFManager_ShouldSuppressMessage = suppress("popout")
    defs.FCFManager_ShouldSuppressMessageFlash = suppress("popout_and_inline")
    function m:OnEvent(event, ...)
        if self.customEventHandler and self.customEventHandler(self, event, ...) then return end
        if self:ConfigEventHandler(event, ...) or self:SystemEventHandler(event, ...) then return end
        self:MessageEventHandler(event, ...)
    end
    function m:OnHyperlinkClick(link, text, button)
        g.EventRegistry:TriggerEvent("ChatFrame.OnHyperlinkClick", self, link, text, button)
        if not g.C_Glue.IsOnGlueScreen() then g.SetItemRef(link, text, button, self) end
    end
    function m:OnHyperlinkEnter(link, text, region, x, y, w, h)
        g.EventRegistry:TriggerEvent("ChatFrame.OnHyperlinkEnter", self, link, text, region, x, y, w, h)
    end
    function m:OnHyperlinkLeave() g.EventRegistry:TriggerEvent("ChatFrame.OnHyperlinkLeave", self) end
    function m:AddMessage(...)
        local secure = g.ScrollingMessageFrameSecureMixin
        local write = secure and secure.AddMessage or writers[self] or writers[g.ChatFrame1]
        write(self, ...)
        if self.addMessageObserver then self.addMessageObserver(self, ...) end
    end
    local function events(f, group, register, voice)
        for _, name in pairs(g.ChatTypeGroup[group]) do
            register(f, name)
            if voice and name == "CHAT_MSG_VOICE_TEXT" then f:RegisterEvent("VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED") end
        end
    end
    function m:RegisterForMessages(...)
        local slot = 1
        for i = 1, select("#", ...) do
            local group = select(i, ...)
            if g.ChatTypeGroup[group] then
                self.messageTypeList[slot], slot = group, slot + 1
                events(self, group, self.RegisterEvent, true)
            end
        end
    end
    function m:RegisterForChannels(...)
        for i = 1, select("#", ...), 2 do
            local slot = (i + 1) / 2
            self.channelList[slot], self.zoneChannelList[slot] = select(i, ...)
        end
    end
    local function contains(list, name)
        for _, value in pairs(list) do if value == name then return true end end
        return false
    end
    function m:ContainsMessageGroup(group) return contains(self.messageTypeList, group) end
    function m:ContainsChannel(channel) return contains(self.channelList, channel) end
    function m:AddMessageGroup(group)
        if not g.ChatTypeGroup[group] then return end
        table.insert(self.messageTypeList, group)
        events(self, group, self.RegisterEvent)
        g.AddChatWindowMessages(self:GetID(), group)
    end
    function m:AddSingleMessageType(name)
        local group = g.ChatTypeGroupInverted[name]
        local info = g.ChatTypeGroup[group]
        if not info then return end
        if not contains(self.messageTypeList, group) then table.insert(self.messageTypeList, group) end
        if contains(info, name) then self:RegisterEvent(name) end
    end
    function m:RemoveMessageGroup(group)
        if not g.ChatTypeGroup[group] then return end
        for i, value in pairs(self.messageTypeList) do
            if value:upper() == group:upper() then self.messageTypeList[i] = nil end
        end
        events(self, group, self.UnregisterEvent)
        g.RemoveChatWindowMessages(self:GetID(), group)
    end
    function m:UnregisterAllMessageGroups()
        for _, group in pairs(self.messageTypeList) do events(self, group, self.UnregisterEvent) end
        self.messageTypeList = {}
    end
    function m:RemoveAllMessageGroups()
        for _, group in pairs(self.messageTypeList) do g.RemoveChatWindowMessages(self:GetID(), group) end
        self:UnregisterAllMessageGroups()
    end
    function m:AddChannel(name)
        local zone = g.AddChatWindowChannel and g.AddChatWindowChannel(self:GetID(), name)
        if not zone then return nil end
        local slot = 1
        while self.channelList[slot] do slot = slot + 1 end
        self.channelList[slot], self.zoneChannelList[slot] = name, zone
        return (g.GetChannelName(name))
    end
    function m:SetChannelEnabled(name, enabled)
        if enabled then self:AddChannel(name) else self:RemoveChannel(name) end
    end
    function m:RemoveChannel(name)
        for i, value in pairs(self.channelList) do
            if value:upper() == name:upper() then self.channelList[i], self.zoneChannelList[i] = nil, nil end
        end
        local id = g.GetChannelName(name)
        g.RemoveChatWindowChannel(self:GetID(), name)
        return id
    end
    function m:RemoveAllChannels()
        for _, name in pairs(self.channelList) do g.RemoveChatWindowChannel(self:GetID(), name) end
        self.channelList, self.zoneChannelList = {}, {}
    end
    function m:AddPrivateMessageTarget(target)
        self:RemoveExcludePrivateMessageTarget(target)
        self.privateMessageList = self.privateMessageList or {}
        self.privateMessageList[target:lower()] = true
    end
    function m:ExcludePrivateMessageTarget(target)
        self:RemovePrivateMessageTarget(target)
        self.excludePrivateMessageList = self.excludePrivateMessageList or {}
        self.excludePrivateMessageList[target:lower()] = true
    end
    function m:RemovePrivateMessageTarget(target)
        if self.privateMessageList then self.privateMessageList[target:lower()] = nil end
    end
    function m:RemoveExcludePrivateMessageTarget(target)
        if self.excludePrivateMessageList then self.excludePrivateMessageList[target:lower()] = nil end
    end
    function m:ReceiveAllPrivateMessages() self.privateMessageList, self.excludePrivateMessageList = nil, nil end
    function m:UpdateColorByID(id, r, green, b)
        self:AdjustMessageColors(function(_, _, _, _, messageID)
            if messageID == id then return true, r, green, b end
            return false
        end)
    end
    function m:GetDefaultChatTarget()
        local kind, target = g.ChatFrameUtil.GetNewcomerChatTarget(self)
        if kind then return kind, target end
        if #self.messageTypeList == 1 and #self.channelList == 0 then return self.messageTypeList[1], nil end
        if #self.messageTypeList == 0 and #self.channelList == 1 then
            local channel = self.channelList[1]
            local id = g.GetChannelName(channel)
            if id == 0 then id = channel end
            return "CHANNEL", id
        end
        return nil
    end
    function m:UpdateDefaultChatTarget()
        local kind, target = self:GetDefaultChatTarget()
        if not kind then return end
        local box = self.editBox
        box:SetChatType(kind)
        box:SetStickyType(kind)
        box:SetChannelTarget(target)
        box:UpdateHeader()
    end
    function m:OnLoad()
        self:SetTimeVisible(120)
        self:SetMaxLines(128)
        self:SetFontObject(g.ChatFontNormal)
        self:SetIndentedWordWrap(true)
        self:SetJustifyH("LEFT")
        for name in ([[PLAYER_ENTERING_WORLD UPDATE_CHAT_COLOR UPDATE_CHAT_WINDOWS CHAT_MSG_CHANNEL CHAT_MSG_COMMUNITIES_CHANNEL
            UPDATE_INSTANCE_INFO UPDATE_CHAT_COLOR_NAME_BY_CLASS CHAT_SERVER_DISCONNECTED CHAT_SERVER_RECONNECTED BN_CONNECTED
            BN_DISCONNECTED PLAYER_REPORT_SUBMITTED ALTERNATIVE_DEFAULT_LANGUAGE_CHANGED NOTIFY_CHAT_SUPPRESSED CAUTIONARY_CHAT_MESSAGE]]):gmatch("%S+") do
            self:RegisterEvent(name)
        end
        self.channelList, self.zoneChannelList, self.messageTypeList = {}, {}, {}
        if era then
            self.flashTimer = 0
            self:RegisterEvent("VARIABLES_LOADED")
            self.defaultLanguage, self.alternativeDefaultLanguage = g.GetDefaultLanguage(), g.GetAlternativeDefaultLanguage()
        else
            for name in ([[SETTINGS_LOADED CLUB_REMOVED NEUTRAL_FACTION_SELECT_RESULT NEWCOMER_GRADUATION
                CHAT_REGIONAL_STATUS_CHANGED CHAT_REGIONAL_SEND_FAILED]]):gmatch("%S+") do self:RegisterEvent(name) end
            g.Settings.SetOnValueChangedCallback("chatStyle", function() g.ChatFrameUtil.UpdateChatFrames() end)
            g.ScrollUtil.InitScrollingMessageFrameWithScrollBar(self, self.ScrollBar, not g.GetCVarBool("chatMouseScroll"))
            self.ScrollBar:SetAlpha(0)
            local anim = self.ScrollToBottomButton.Flash.FlashAnim
            anim.FadeIn:SetEndDelay(g.ChatFrameConstants.ScrollToBottomFlashInterval)
            anim.FadeOut:SetEndDelay(g.ChatFrameConstants.ScrollToBottomFlashInterval)
        end
    end
    function m:OnUpdate(elapsed)
        if era then
            local flash = g[self:GetName() .. "ButtonFrameBottomButtonFlash"]
            if not flash then return end
            if self:AtBottom() then if flash:IsShown() then flash:Hide() end; return end
            local time, interval = self.flashTimer + elapsed, g.ChatFrameConstants.ScrollToBottomFlashInterval
            self.flashTimer = time % interval
            if time >= interval then if flash:IsShown() then flash:Hide() else flash:Show() end end
        else
            local flash = self.ScrollToBottomButton.Flash
            if not flash then return end
            local blink = not self:AtBottom()
            if blink == flash.FlashAnim:IsPlaying() then return end
            if blink then
                g.ChatFrameUtil.StartFlash(flash, flash.FlashAnim)
                g.FCF_FadeInScrollbar(self)
            else
                g.ChatFrameUtil.StopFlash(flash, flash.FlashAnim, false)
            end
        end
    end
    function m:ConfigEventHandler(event, ...)
        if g.C_Glue.IsOnGlueScreen() and not g.C_GameRules.IsGameRuleActive(g.Enum.GameRule.FrontEndChat) then return end
        local arg, a, b, c = ...
        if event == "PLAYER_ENTERING_WORLD" or not era and event == "NEUTRAL_FACTION_SELECT_RESULT" then
            self.defaultLanguage, self.alternativeDefaultLanguage = g.GetDefaultLanguage(), g.GetAlternativeDefaultLanguage()
            if not era and event == "PLAYER_ENTERING_WORLD" and self == g.DEFAULT_CHAT_FRAME then
                self.editBox:UpdateNewcomerEditBoxHint()
                if arg then g.C_Timer.After(3, g.ChatFrameUtil.CheckShowNewcomerGraduation) end
            end
        elseif not era and event == "SETTINGS_LOADED" then
            g.ChatFrameUtil.UpdateChatFrames()
            return
        elseif event == "ALTERNATIVE_DEFAULT_LANGUAGE_CHANGED" then
            self.alternativeDefaultLanguage = g.GetAlternativeDefaultLanguage()
        elseif not era and event == "NEWCOMER_GRADUATION" then
            g.ChatFrameUtil.CheckShowNewcomerGraduation(true)
        elseif event == "UPDATE_CHAT_WINDOWS" then
            local id = self:GetID()
            local _, size, _, _, _, _, shown = g.FCF_GetChatWindowInfo(id)
            if size > 0 then
                local file, _, flags = self:GetFont()
                self:SetFont(file, size, flags)
            end
            if shown and not self.minimized then self:Show() end
            self:UnregisterAllMessageGroups()
            self:RegisterForMessages(g.GetChatWindowMessages(id))
            self:RegisterForChannels(g.GetChatWindowChannels(id))
            self:UpdateDefaultChatTarget()
            if not g.C_Glue.IsOnGlueScreen() and not self.checkedGMOTD and self:IsEventRegistered("GUILD_MOTD") then
                self.checkedGMOTD = true
                g.ChatFrameUtil.DisplayGMOTD(self, g.C_GuildInfo.GetMOTD())
            end
        elseif event == "UPDATE_CHAT_COLOR" or event == "UPDATE_CHAT_COLOR_NAME_BY_CLASS" then
            local function update(info)
                if not info then return end
                if event == "UPDATE_CHAT_COLOR" then
                    info.r, info.g, info.b = a, b, c
                    self:UpdateColorByID(info.id, a, b, c)
                else info.colorNameByClass = a end
            end
            local name = arg:upper()
            if g.ChatTypeInfo[name] then
                update(g.ChatTypeInfo[name])
                if name == "WHISPER" then update(g.ChatTypeInfo.REPLY) end
            elseif not era and event == "UPDATE_CHAT_COLOR" then update(g.ChatAdditionalColors[name]) end
        elseif era and event == "VARIABLES_LOADED" then
            if g.GetCVarBool("chatMouseScroll") then
                self:SetScript("OnMouseWheel", g.FloatingChatFrame_OnMouseScroll)
                self:EnableMouseWheel(true)
            end
            self:UnregisterEvent(event)
        else return end
        return true
    end
    if not era then
        m.PlayerLevelChanged = mapExtensionPoint
        function m:PlayerLevelUp(...) g.ChatFrameUtil.DisplayLevelUp(self, ...) end
    end
    function m:SystemEventHandler(event, ...)
        local arg, second = ...
        local function system(msg)
            local info = g.ChatTypeInfo.SYSTEM
            self:AddMessage(msg, info.r, info.g, info.b, info.id)
        end
        if event == "TIME_PLAYED_MSG" then g.ChatFrameUtil.DisplayTimePlayed(self, arg, second)
        elseif event == "PLAYER_LEVEL_UP" then
            if era then g.ChatFrameUtil.DisplayLevelUp(self, ...) else self:PlayerLevelUp(...) end
        elseif not era and event == "PLAYER_LEVEL_CHANGED" then self:PlayerLevelChanged(...)
        elseif event == "GUILD_MOTD" then g.ChatFrameUtil.DisplayGMOTD(self, ...)
        elseif event == "UPDATE_INSTANCE_INFO" then
            if g.RaidFrame.hasRaidInfo and g.RaidFrame.slashCommand and self == g.DEFAULT_CHAT_FRAME
                and g.GetNumSavedInstances() + g.GetNumSavedWorldBosses() == 0 then
                system(g.NO_RAID_INSTANCES_SAVED)
                g.RaidFrame.slashCommand = nil
            end
        elseif event == "CHAT_SERVER_DISCONNECTED" or event == "CHAT_SERVER_RECONNECTED" then system(g[event .. "_MESSAGE"])
        elseif event == "BN_CONNECTED" or event == "BN_DISCONNECTED" then
            if event == "BN_CONNECTED" then
                if era or not arg then system(g.BN_CHAT_CONNECTED) end
            elseif era or not second then system(g.BN_CHAT_DISCONNECTED) end
            return
        elseif not era and (event == "CHAT_REGIONAL_STATUS_CHANGED" or event == "CHAT_REGIONAL_SEND_FAILED") then
            local prefix = g.DoesActivePlayerHaveMentorStatus() and "NPEV2_CHAT_" or "NPEV2_REGIONAL_CHAT_"
            system(g[prefix .. (event == "CHAT_REGIONAL_STATUS_CHANGED" and arg and "AVAILABLE" or "UNAVAILABLE")])
        elseif event == "NOTIFY_CHAT_SUPPRESSED" then
            if not era and g.C_SocialRestrictions.IsAgeVerificationRestricted() then
                system(g.C_SocialRestrictions.IsAgeVerificationRestrictedMinor() and g.AGE_RESTRICTED_CHAT_MINOR or g.AGE_RESTRICTED_CHAT_UNVERIFIED)
            else
                local link = ("|Haadcopenconfig|h[%s]"):format(g.RESTRICT_CHAT_CONFIG_HYPERLINK)
                system(g.RESTRICT_CHAT_CHATFRAME_FORMAT:format(g.RESTRICT_CHAT_MESSAGE_SUPPRESSED, g.LIGHTBLUE_FONT_COLOR:WrapTextInColorCode(link)))
            end
        elseif event == "PLAYER_REPORT_SUBMITTED" then g.FCF_RemoveAllMessagesFromChanSender(self, arg)
        elseif not era and event == "CLUB_REMOVED" then
            for _, id in pairs(g.C_ChatInfo.GetClubStreamIDs(arg)) do
                local channel = g.ChatFrameUtil.GetCommunitiesChannelName(arg, id)
                g.FCF_IterateActiveChatWindows(function(window)
                    if window:ContainsChannel(channel) then g.ChatFrameUtil.RemoveCommunitiesChannel(window, arg, id, true) end
                end)
            end
            return
        elseif not era and event == "DISPLAY_EVENT_TOAST_LINK" then
            g.EventToastManagerFrame:DisplayToastLink(self, ...)
            return
        else return end
        return true
    end
    -- Use event replay's formatter for normal sender lines. Specialized notices, Discord and BN rich content are partial.
    local senderKinds = {}
    for name in ([[SAY YELL WHISPER WHISPER_INFORM BN_WHISPER BN_WHISPER_INFORM PARTY PARTY_LEADER PARTY_GUIDE RAID RAID_LEADER
        RAID_WARNING INSTANCE_CHAT INSTANCE_CHAT_LEADER GUILD GUILD_ITEM_LOOTED OFFICER EMOTE TEXT_EMOTE CHANNEL COMMUNITIES_CHANNEL
        AFK DND MONSTER_SAY MONSTER_YELL MONSTER_WHISPER MONSTER_EMOTE MONSTER_PARTY VOICE_TEXT]]):gmatch("%S+") do senderKinds[name] = true end
    function m:MessageEventHandler(event, ...)
        if g.TextToSpeechFrame_MessageEventHandler then g.TextToSpeechFrame_MessageEventHandler(self, event, ...) end
        local first, second = ...
        if event == "CAUTIONARY_CHAT_MESSAGE" then
            g.ChatFrameUtil.HandleCautionaryChatMessage(first, second)
        elseif event == "VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED" then
            if second and not self.isTranscribing then g.ChatFrameUtil.DisplaySystemMessage(self, g.SPEECH_TO_TEXT_STARTED) end
            self.isTranscribing = second
        elseif event:sub(1, 8) == "CHAT_MSG" then
            if select(16, ...) then return true end
            local kind = event:sub(10)
            if kind == "WHISPER" and select(6, ...) == "GM" then return end
            local args = g.SafePack(...)
            local r = { g.ChatFrameUtil.ProcessMessageEventFilters(self, event, unpack(args, 1, 14)) }
            if r[1] then return true end
            if kind == "VOICE_TEXT" and not g.GetCVarBool("speechToText") then return end
            local infoType, info = kind, g.ChatTypeInfo[kind]
            if kind == "COMMUNITIES_CHANNEL" or kind:sub(1, 7) == "CHANNEL" and kind ~= "CHANNEL_LIST"
                and not (kind == "CHANNEL_NOTICE_USER" and r[2] == "INVITE") then
                local found = false
                for i, name in pairs(self.channelList) do
                    if #(r[5] or "") > #name and ((r[8] or 0) > 0 and self.zoneChannelList[i] == r[8] or name:upper() == (r[10] or ""):upper()) then
                        found, infoType = true, "CHANNEL" .. r[9]
                        info = g.ChatTypeInfo[infoType]
                        if kind == "CHANNEL_NOTICE" and r[2] == "YOU_LEFT" then self.channelList[i], self.zoneChannelList[i] = nil, nil end
                        break
                    end
                end
                if not found or not info then
                    if era or self ~= g.DEFAULT_CHAT_FRAME or r[2] ~= "YOU_CHANGED" or not g.C_ChatInfo.IsChannelRegionalForChannelID(r[8])
                        or self:AddChannel(g.C_ChatInfo.GetChannelShortcutForChannelID(r[8])) == nil then return true end
                end
            end
            local group = g.ChatFrameUtil.GetChatCategory(kind)
            local target = g.FCFManager_GetChatTarget(group, r[3], r[9])
            if g.FCFManager_ShouldSuppressMessage(self, group, target) then return true end
            local sender = (r[3] or ""):lower()
            if group == "WHISPER" or group == "BN_WHISPER" then
                if self.privateMessageList and not self.privateMessageList[sender] then return true end
                if self.excludePrivateMessageList and self.excludePrivateMessageList[sender] and g.GetCVar("whisperMode") ~= "popout_and_inline" then return true end
            end
            if self.privateMessageList then
                if (group == "BN_INLINE_TOAST_ALERT" or group == "BN_WHISPER_PLAYER_OFFLINE") and not self.privateMessageList[sender] then return true end
                if group == "SYSTEM" then
                    local found, message = false, r[2]:lower()
                    for name in pairs(self.privateMessageList) do
                        if message == g.ERR_CHAT_PLAYER_NOT_FOUND_S:format(name):lower() or message == g.ERR_FRIEND_ONLINE_SS:format(name, name):lower()
                            or message == g.ERR_FRIEND_OFFLINE_S:format(name):lower() then found = true; break end
                    end
                    if not found then return true end
                end
            end
            if senderKinds[kind] and info then
                -- ChatFrameOverrides.lua captures the arrival time for the message formatter.
                local msgTime = env.level9 and g.time()
                local function format(text) return env.chatLine(event, msgTime, text, unpack(r, 3, 15)) end
                local line = g.C_ChatInfo.IsChatLineCensored(r[12]) and r[2] or format(r[2])
                local accessID = g.ChatHistory_GetAccessID(group, target)
                local typeID = g.ChatHistory_GetAccessID(infoType, target, r[13] or r[14])
                self:AddMessage(line, info.r, info.g, info.b, info.id, accessID, typeID, event, args, format)
            elseif info then
                local line = env.chatLine(event, env.level9 and g.time(), unpack(r, 2, 15))
                if line then self:AddMessage(line, info.r, info.g, info.b, info.id) end
            end
            if kind == "WHISPER" or kind == "BN_WHISPER" then
                g.ChatFrameUtil.SetLastTellTarget(r[3], kind)
                if not self.tellTimer or g.GetTime() > self.tellTimer then g.PlaySound(g.SOUNDKIT.TELL_MESSAGE) end
                self.tellTimer = g.GetTime() + g.ChatFrameConstants.WhisperSoundAlertCooldown
                if g.FlashClientIcon then g.FlashClientIcon() end
            end
            g.ChatFrameUtil.FlashTabIfNotShown(self, info, kind, group, target)
            return true
        end
    end
    -- Shared/ChatFrameEditBox.lua and Classic, Mainline/ChatFrameEditBoxOverrides.lua.
    local edit = {}
    function edit:DoesCurrentChannelTargetMatch(id)
        return self:GetChatType() == "CHANNEL" and self:GetChannelTarget() == id
    end
    function edit:UpdateNewcomerEditBoxHint(exclude)
        if era then self.prompt:SetShown(not self.header:IsShown()); return end
        if not self.isGM and not self.header:IsShown() and g.IsActivePlayerNewcomer() then
            local id = g.ChatFrameUtil.GetFirstChannelIDOfChannelMatchingRuleset(g.Enum.ChatChannelRuleset.Mentor, exclude)
            self.NewcomerHint:SetShown(id)
            if id then
                self:SetAlpha(1)
                if self:DoesCurrentChannelTargetMatch(id) then self.NewcomerHint:SetText(g.NPEV2_CHAT_HELP_HINT_HERE)
                else self.NewcomerHint:SetFormattedText(g.NPEV2_CHAT_HELP_HINT_DIFFERENT, g.ChatFrameUtil.GetSlashCommandForChannelOpenChat(id)) end
            end
        else self.NewcomerHint:Hide() end
        self.prompt:SetShown(not self.header:IsShown() and not self.NewcomerHint:IsShown())
    end
    for key, fn in pairs(edit) do defs["ChatFrameEditBoxMixin." .. key] = fn end
    local function controls(frame)
        local box = frame.editBox
        if box then
            for key in pairs(edit) do box[key] = g.ChatFrameEditBoxMixin[key] end
            box.UpdateHeader = g.ChatFrameEditBoxMixin.UpdateHeader
            box.header = box.header or box:CreateFontString(nil, "ARTWORK", "ChatFontNormal")
            box.prompt = box.prompt or box:CreateFontString(nil, "ARTWORK", "ChatFontNormal")
            if not era then box.NewcomerHint = rawget(box, "NewcomerHint") or box:CreateFontString(nil, "ARTWORK", "ChatFontNormal") end
        end
        if era then frame.flashTimer = 0; return end
        -- Mainline/FloatingChatFrame.xml supplies these before OnLoad.
        frame.ScrollBar = rawget(frame, "ScrollBar") or g.CreateFrame("Frame", nil, frame)
        local button = rawget(frame, "ScrollToBottomButton") or g.CreateFrame("Button", nil, frame)
        frame.ScrollToBottomButton = button
        if not rawget(button, "Flash") then
            button.Flash = button:CreateTexture()
            button.Flash:Hide()
            local anim = button.Flash:CreateAnimationGroup()
            button.Flash.FlashAnim = anim
            anim:SetLooping("REPEAT")
            anim.FadeIn, anim.FadeOut = anim:CreateAnimation("Alpha"), anim:CreateAnimation("Alpha")
            for i, fade in ipairs({ anim.FadeIn, anim.FadeOut }) do
                fade:SetOrder(i)
                fade:SetDuration(.1)
                fade:SetFromAlpha(i - 1)
                fade:SetToAlpha(2 - i)
            end
        end
    end
    for key, fn in pairs(m) do defs["ChatFrameMixin." .. key] = fn end
    local after = env.after9
    env.after9 = function()
        after()
        for i = 1, 10 do
            local frame = g["ChatFrame" .. i]
            if frame and g.ChatFrameMixin then
                controls(frame)
                writers[frame] = rawget(frame, "AddMessage")
                frame.messageTypeList = frame.messageTypeList or { g.GetChatWindowMessages(i) }
                frame.channelList, frame.zoneChannelList = frame.channelList or {}, frame.zoneChannelList or {}
                for key in pairs(m) do
                    if not rawget(frame, key) then rawset(frame, key, g.ChatFrameMixin[key]) end
                end
                -- The source loader omits the secure scrolling mixin. Wrap the native sink in both modes.
                frame.AddMessage = m.AddMessage
            end
        end
    end
end

-- Blizzard_GameTooltip/Classic and Mainline/GameTooltip.lua, SharedXMLGame/Tooltip/TooltipComparisonManager.lua.
local function compareTooltips(defs, env, era)
    local g = _G
    local after = env.after9
    env.after9 = function()
        after()
        for _, prefix in ipairs({ "", "ItemRef" }) do
            local tip = g[prefix == "" and "GameTooltip" or "ItemRefTooltip"]
            local a, b = g[prefix .. "ShoppingTooltip1"], g[prefix .. "ShoppingTooltip2"]
            if tip and a and b then
                tip.shoppingTooltips = { a, b }
                if not era and g.GameTooltipDataMixin then
                    for _, t in ipairs({ tip, a, b }) do
                        t.GetPrimaryTooltipInfo = g.GameTooltipDataMixin.GetPrimaryTooltipInfo
                        t.GetPrimaryTooltipData = g.GameTooltipDataMixin.GetPrimaryTooltipData
                    end
                    -- Shopping frames receive already resolved C_TooltipInfo data.
                    for _, shopping in ipairs({ a, b }) do
                        shopping.ProcessInfo = function(self, info)
                            local data = info.tooltipData
                            self.infoList = { info }
                            self._item = { id = data.id, name = data.lines[1] and data.lines[1].leftText, link = data.hyperlink, guid = data.guid }
                            for _, line in ipairs(data.lines) do
                                if line.rightText then self:AddDoubleLine(line.leftText, line.rightText)
                                else self:AddLine(line.leftText) end
                            end
                        end
                    end
                end
            end
        end
        if not era and g.TooltipComparisonManager and g.GameTooltip and g.GameTooltip.shoppingTooltips then
            local listener = g.CreateFrame("Frame")
            listener:RegisterEvent("TOOLTIP_SHOW_ITEM_COMPARISON")
            listener:SetScript("OnEvent", function(_, _, ref, tip, anchor)
                if tip and tip.shoppingTooltips then g.TooltipComparisonManager:CompareItem(ref, tip, anchor) end
            end)
        end
    end
    local function side(tip, anchor, width)
        local left, right = anchor:GetLeft(), anchor:GetRight()
        if not era then
            left = math.min(left or math.huge, tip:GetLeft() or math.huge)
            if left == math.huge then left = 0 end
            right = math.max(right or 0, tip:GetRight() or 0)
        end
        left, right = left or 0, g.GetScreenWidth() - (right or 0)
        local kind = not era and call(anchor, "GetAnchorType") or tip:GetAnchorType()
        local pos = era and tip.overrideComparisonAnchorSide
        if not pos then
            if width < left and (kind == "ANCHOR_LEFT" or kind == "ANCHOR_TOPLEFT" or kind == "ANCHOR_BOTTOMLEFT") then pos = "left"
            elseif width < right and (kind == "ANCHOR_RIGHT" or kind == "ANCHOR_TOPRIGHT" or kind == "ANCHOR_BOTTOMRIGHT") then pos = "right"
            else pos = right < left and "left" or "right" end
        end
        if kind and kind ~= "ANCHOR_PRESERVE" and width > 0 then
            local shift = pos == "left" and math.max(0, width - left) or math.min(0, right - width)
            local target = not era and anchor.SetAnchorType and anchor or tip
            if shift ~= 0 then target:SetAnchorType(kind, shift, 0) end
        end
        return pos == "left"
    end
    local function own(tip, t)
        t:SetOwner(tip, "ANCHOR_NONE", 0, 0)
        t:ClearAllPoints()
    end
    if era then
        function defs.GameTooltip_AdvanceSecondaryCompareItem(tip)
            if g.GetCVarBool("allowCompareWithToggle") then (tip or g.GameTooltip):AdvanceSecondaryCompareItem() end
        end
        function defs.GameTooltip_CycleSecondaryComparedItem(tip)
            g.GameTooltip_AdvanceSecondaryCompareItem(tip)
            if tip.shoppingTooltips[1]:IsShown() then g.GameTooltip_ShowCompareItem(tip) end
        end
        function defs.GameTooltip_InitializeComparisonTooltips(tip, anchor)
            tip = tip or g.GameTooltip
            if tip.needsReset then
                tip:ResetSecondaryCompareItem()
                g.GameTooltip_AdvanceSecondaryCompareItem(tip)
                tip.needsReset = false
            end
            return tip, anchor or tip.overrideComparisonAnchorFrame or tip, unpack(tip.shoppingTooltips)
        end
        function defs.GameTooltip_AnchorComparisonTooltips(tip, anchor, a, b, first, second)
            local left = side(tip, anchor, (first and a:GetWidth() or 0) + (second and b:GetWidth() or 0))
            if second then own(tip, b) else b:Hide() end
            own(tip, a)
            if left then
                a:SetPoint("TOPRIGHT", anchor, "TOPLEFT", 0, -10)
                if second then b:SetPoint("TOPRIGHT", a, "TOPLEFT") end
            elseif second then
                b:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 0, -10)
                a:SetPoint("TOPLEFT", b, "TOPRIGHT")
            else a:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 0, -10) end
        end
        function defs.GameTooltip_ShowCompareItem(tip, anchor)
            local t, owner, a, b = g.GameTooltip_InitializeComparisonTooltips(tip, anchor)
            g.GameTooltip_AnchorComparisonTooltips(t, owner, a, b, a:SetCompareItem(b, t))
            a:SetCompareItem(b, t)
            a:Show()
        end
        return
    end
    for _, mixin in ipairs({ "GameTooltipDataMixin.", "TooltipDataHandlerMixin." }) do
        defs[mixin .. "GetPrimaryTooltipInfo"] = function(t) return t.infoList and t.infoList[1] end
        defs[mixin .. "GetPrimaryTooltipData"] = function(t)
            local info = t:GetPrimaryTooltipInfo()
            return info and info.tooltipData
        end
    end
    function defs.GameTooltip_SuppressAutomaticCompareItem(tip) tip.suppressAutomaticCompareItem = true end
    function defs.GameTooltip_ShowCompareItem(tip, anchor)
        tip = tip or g.GameTooltip
        local ref = g.TooltipComparisonManager:CreateComparisonItem(tip:GetPrimaryTooltipData())
        if ref then g.C_TooltipComparison.CompareItem(ref, tip, anchor) end
    end
    function defs.GameTooltip_CycleSecondaryComparedItem() g.TooltipComparisonManager:CycleItem() end
    local m = {}
    function m:CreateComparisonItem(data)
        if not data or data.type ~= g.Enum.TooltipDataType.Item then return end
        if data.guid then return { guid = data.guid, overrideItemLevel = data.overrideItemLevel } end
        if data.hyperlink and data.hyperlink ~= "" then return { hyperlink = data.hyperlink, overrideItemLevel = data.overrideItemLevel } end
    end
    function m:Initialize(tip, anchor)
        self.tooltip, self.anchorFrame = tip, anchor or tip
        for _, t in ipairs(tip.shoppingTooltips) do own(tip, t) end
    end
    function m:IsComparisonItemDifferent(ref)
        local old = self.comparisonItem
        if not old or not ref then return true end
        if old.guid and ref.guid then return old.guid ~= ref.guid end
        return not old.hyperlink or old.hyperlink ~= ref.hyperlink
    end
    function m:CompareItem(ref, tip, anchor)
        if not ref then self:Clear(); return end
        self:Initialize(tip, anchor)
        if self:IsComparisonItemDifferent(ref) then
            self.comparisonItem, self.comparisonIndex, self.compareInfo = ref, 1, g.C_TooltipComparison.GetItemComparisonInfo(ref)
        end
        self:RefreshItems()
    end
    function m:CycleItem()
        if self.comparisonIndex and g.GetCVarBool("allowCompareWithToggle") then
            self.comparisonIndex = self.comparisonIndex + 1
            self:RefreshItems()
        end
    end
    function m:GetSecondaryItem()
        local items = self.compareInfo.additionalItems
        if not items[self.comparisonIndex] and self.comparisonIndex > 1 then self.comparisonIndex = 1 end
        return items[self.comparisonIndex]
    end
    function m:GetComparisonItemData(ref)
        if ref and ref.guid then return g.C_TooltipInfo.GetItemByGUID(ref.guid) end
        if ref and ref.hyperlink then return g.C_TooltipInfo.GetHyperlink(ref.hyperlink) end
    end
    function m:SetItemTooltip(primary)
        local ref = primary and self.compareInfo.item or self:GetSecondaryItem()
        local data = self:GetComparisonItemData(ref)
        if not data then return end
        local t = self.tooltip.shoppingTooltips[primary and 1 or 2]
        local method, methods = self.compareInfo.method, g.Enum.TooltipComparisonMethod
        local paired = method == methods.WithBagMainHandItem or method == methods.WithBagOffHandItem
        t:ClearLines()
        t.CompareHeader:Show()
        t.CompareHeader.Label:SetText(not primary and paired and g.IF_EQUIPPED_TOGETHER or g.EQUIPPED)
        t.CompareHeader:SetWidth(t.CompareHeader.Label:GetWidth() + 30)
        t:ProcessInfo({ tooltipData = data, append = true })
        if primary or method == methods.Single then
            local other = method ~= methods.Single and self:GetSecondaryItem() or nil
            local delta = g.C_TooltipComparison.GetItemComparisonDelta(self.comparisonItem, ref, other, paired)
            if delta and #delta > 0 then
                g.GameTooltip_AddBlankLineToTooltip(t)
                g.GameTooltip_AddNormalLine(t, method == methods.WithBothHands and g.ITEM_DELTA_MULTIPLE_COMPARISON_DESCRIPTION or g.ITEM_DELTA_DESCRIPTION)
                for _, line in ipairs(delta) do g.GameTooltip_AddHighlightLine(t, line) end
            end
        end
        return true
    end
    function m:AnchorShoppingTooltips(first, second)
        local tip, anchor = self.tooltip, self.anchorFrame
        local a, b = unpack(tip.shoppingTooltips)
        a:SetShown(first)
        b:SetShown(second)
        local box = anchor.IsEmbedded and anchor:GetParent():GetParent() or anchor
        local left = side(tip, box, (first and a:GetWidth() or 0) + (second and b:GetWidth() or 0))
        a:SetPoint("TOP", anchor, 0, 0)
        if second then b:SetPoint("TOP", anchor, 0, 0) end
        if left then
            a:SetPoint("RIGHT", box, "LEFT")
            if second then b:SetPoint("TOPRIGHT", a, "TOPLEFT") end
        elseif second then
            b:SetPoint("LEFT", box, "RIGHT")
            a:SetPoint("TOPLEFT", b, "TOPRIGHT")
        else a:SetPoint("LEFT", box, "RIGHT") end
    end
    function m:RefreshItems()
        if self.compareInfo then self:AnchorShoppingTooltips(self:SetItemTooltip(true), self:SetItemTooltip(false)) end
    end
    for key, fn in pairs(m) do defs["TooltipComparisonManager." .. key] = fn end
end

-- Blizzard_UIPanels_Game/{Vanilla,Mainline}/QuestInfo.lua and QuestInfo.xml.
local function questWindows(defs, early, env, era)
    local g = _G
    local after = env.after9
    env.after9 = function()
        after()
        for name,template in pairs({QuestInfoRewardsFrame="Large",MapQuestInfoRewardsFrame="Small"}) do
            local frame = g[name]
            if frame then
                frame.buttonTemplate = template.."QuestRewardItemButtonTemplate"
                frame.RewardButtons = rawget(frame, "RewardButtons") or {}
                frame.RewardButtons[1] = frame.RewardButtons[1] or g[name.."QuestInfoItem1"]
            end
        end
        -- Vanilla/QuestLogFrame.lua starts with no watches. Census rows belong to the recorder.
        if era then g.QUEST_WATCH_LIST = {} end
    end
    function defs.QuestInfo_GetRewardButton(frame,index)
        local button = frame.RewardButtons[index]
        if not button then
            button = g.CreateFrame("BUTTON","$parentQuestInfoItem"..index,frame,frame.buttonTemplate)
            frame.RewardButtons[index] = button
        end
        if not era then
            button.currencyInfo = nil
            button:UpdateQuestRewardContextFlags(nil)
            -- The packaged reward mixin has no context implementation.
            button.questRewardContextFlags = nil
            if button.QuestRewardContextIcon then
                button.QuestRewardContextIcon:SetAtlas(nil)
                button.QuestRewardContextIcon:Hide()
            end
        end
        return button
    end
    if era then
        function defs.GetQuestIDFromLogIndex(index)
            if type(index) == "number" then return (select(8,g.GetQuestLogTitle(index))) end
            return nil
        end
        -- The source loader's private QUEST_WATCH_LIST cannot reflect the live character.
        function early.AutoQuestWatch_Insert(index,timer)
            local list = g.QUEST_WATCH_LIST
            local id = g.GetQuestIDFromLogIndex(index)
            if #list >= g.MAX_WATCHABLE_QUESTS then
                local lowest,slot = g.MAX_QUEST_WATCH_TIMER
                for i,watch in ipairs(list) do
                    if watch.timer ~= g.QUEST_WATCH_NO_EXPIRE and watch.timer <= lowest then
                        lowest,slot = watch.timer,i
                    end
                end
                if not slot then return end
                local old = table.remove(list,slot)
                g.RemoveQuestWatch(g.GetQuestLogIndexByID(old.id))
            end
            table.insert(list,{id=id,timer=timer})
            g.AddQuestWatch(index)
        end
    end
    -- Classic and Mainline/QuestFrame.lua. Vanilla has 25 named buttons.
    -- Mainline uses a pool and replaces the formatted title with plain text.
    function defs.QuestFrameGreetingPanel_OnShow()
        local panel = g.QuestFrameGreetingPanel
        local pool = panel.titleButtonPool
        if not era then pool:ReleaseAll() end
        g.QuestFrameRewardPanel:Hide()
        g.QuestFrameProgressPanel:Hide()
        g.QuestFrameDetailPanel:Hide()
        g.QuestFrame_HideQuestPortrait()
        local portrait = era and g.QuestNPCModel or g.QuestModelScene
        if portrait then portrait:Hide(); portrait:SetParent(nil) end
        if g.GetCVar("instantQuestText") == "0" then
            g.QuestGreetingScrollChildFrame:SetAlpha(0)
            g.UIFrameFadeIn(g.QuestGreetingScrollChildFrame,g.QUESTINFO_FADE_IN)
        end
        local material = g.QuestFrame_GetMaterial() or "Parchment"
        g.QuestFrame_SetMaterial(panel,material)
        g.GreetingText:SetText(g.GetGreetingText())
        g.QuestFrame_SetTextColor(g.GreetingText,material)
        g.QuestFrame_SetTitleTextColor(g.CurrentQuestsText,material)
        g.QuestFrame_SetTitleTextColor(g.AvailableQuestsText,material)
        local active,available = g.GetNumActiveQuests(),g.GetNumAvailableQuests()
        local divider = g.QuestGreetingFrameHorizontalBreak
        divider:SetShown(active > 0 and available > 0)
        local function rows(header,count,isActive)
            header:SetShown(count > 0)
            if count == 0 then return end
            if not isActive and active > 0 then
                header:SetPoint("TOPLEFT","QuestGreetingFrameHorizontalBreak","BOTTOMLEFT",-12,-10)
            else header:SetPoint("TOPLEFT","GreetingText","BOTTOMLEFT",0,-10) end
            local previous
            for i=1,count do
                local index = isActive and i or active+i
                local button = era and g["QuestTitleButton"..index] or pool:Acquire()
                local title,complete,trivial
                if isActive then title,complete = g.GetActiveTitle(i) else title = g.GetAvailableTitle(i) end
                if not era then
                    if isActive then
                        trivial = g.IsActiveQuestTrivial(i)
                        g.QuestUtil.ApplyQuestIconActiveToTextureForQuestID(button.Icon,g.GetActiveQuestID(i),complete)
                    else
                        local freq,repeatable,legendary,id,important,meta,info
                        trivial,freq,repeatable,legendary,id,important,meta,info = g.GetAvailableQuestInfo(i)
                        g.QuestUtil.ApplyQuestIconOfferToTextureForQuestID(button.Icon,id,legendary,freq,repeatable,important,meta,info)
                    end
                    local shade = trivial and (isActive and .75 or .5) or 1
                    button.Icon:SetVertexColor(shade,shade,shade)
                end
                button:SetFormattedText(trivial and g.TRIVIAL_QUEST_DISPLAY or g.NORMAL_QUEST_DISPLAY,title)
                local height = button:GetTextHeight()+2
                if not era then
                    local font = button:GetFontString()
                    local light = g.QuestTextContrast.UseLightText()
                    font:SetFixedColor(not not light)
                    if light then font:SetTextColor(g.STONE_MATERIAL_TEXT_COLOR:GetRGB()) end
                    height = math.max(height,button.Icon:GetHeight())
                end
                button:SetHeight(height)
                button:SetID(i)
                button.isActive = isActive and 1 or 0
                if previous then button:SetPoint("TOPLEFT",previous,"BOTTOMLEFT",0,-2)
                else button:SetPoint("TOPLEFT",header:GetName(),"BOTTOMLEFT",-10,-5) end
                if not era then button:SetText(title) end
                button:Show()
                previous = era and button:GetName() or button
            end
            return previous
        end
        local last = rows(g.CurrentQuestsText,active,true)
        if active > 0 and available > 0 then divider:SetPoint("TOPLEFT",last,"BOTTOMLEFT",22,-10) end
        rows(g.AvailableQuestsText,available,false)
        if era then
            for i=active+available+1,g.MAX_NUM_QUESTS do g["QuestTitleButton"..i]:Hide() end
        end
    end
end

local function questPanels(defs, env, era)
    local g = _G
    if not era then
        -- Blizzard_WorldMap and QuestLogOwnerMixin. The map owns the side panel.
        local map = env.frames9.WorldMapFrame
        map.QuestLog = g.QuestMapFrame
        function map:HandleUserActionOpenQuestLog(mapID)
            g.ShowUIPanel(self)
            if self:IsShown() then call(self.QuestLog, "Show") end
            if mapID then self:SetMapID(mapID) end
        end
        function map:HandleUserActionToggleQuestLog()
            if self:IsShown() and call(self.QuestLog, "IsShown") then
                g.HideUIPanel(self)
            else
                self:HandleUserActionOpenQuestLog()
            end
        end
        defs.OpenQuestLog = function(mapID)
            if g.WorldMapFrame and not g.C_GameRules.IsGameRuleActive(g.Enum.GameRule.WorldMapDisabled) then
                g.WorldMapFrame:HandleUserActionOpenQuestLog(mapID)
            end
        end
        defs.ToggleQuestLog = function()
            if g.WorldMapFrame and not g.C_GameRules.IsGameRuleActive(g.Enum.GameRule.WorldMapDisabled) then
                g.WorldMapFrame:HandleUserActionToggleQuestLog()
            end
        end
        return
    end

    -- Vanilla/QuestLogFrame.lua. XML normally calls QuestLog_OnShow on the visibility transition.
    defs.ToggleQuestLog = function()
        local panel = g.QuestLogFrame
        if not panel then return end
        if panel:IsVisible() then g.HideUIPanel(panel); return end
        g.ShowUIPanel(panel)
        if panel:IsVisible() and not panel:GetScript("OnShow") then
            g.QuestLog_SetSelection(g.GetQuestLogSelection())
            g.QuestLog_Update()
        end
    end
    defs.QuestLog_Update = function()
        local panel = g.QuestLogFrame
        if not panel then return end
        local entries, quests = g.GetNumQuestLogEntries()
        call(g.EmptyQuestLogFrame, "SetShown", entries == 0)
        call(g.QuestLogFrameAbandonButton, "SetEnabled", entries > 0)
        call(g.QuestLogDetailScrollFrame, "SetShown", entries > 0)
        call(g.QuestLogExpandButtonFrame, "SetShown", entries > 0)
        if entries == 0 then panel.hasTimer = nil end
        call(g.QuestLogQuestCount, "SetText", g.QUEST_LOG_COUNT_TEMPLATE:format(quests, g.MAX_QUESTLOG_QUESTS))
        local list, size = g.QuestLogListScrollFrame, g.QUESTS_DISPLAYED
        g.FauxScrollFrame_Update(list, entries, size, g.QUESTLOG_QUEST_HEIGHT, nil, nil, nil, g.QuestLogHighlightFrame, 293, 316)
        local offset = g.FauxScrollFrame_GetOffset(list)
        call(g.QuestLogHighlightFrame, "Hide")
        for i = 1, size do
            local button, row = g["QuestLogTitle" .. i], i + offset
            call(button, "SetShown", row <= entries)
            if row <= entries then
                local title, _, _, header, _, _, _, id, _, display = g.GetQuestLogTitle(row)
                title = title or ""
                if not header then title = "  " .. (display and id .. " - " or "") .. title end
                call(button, "SetText", title)
                local selected = panel.selectedButtonID and g.GetQuestLogSelection() == row
                call(button, selected and "LockHighlight" or "UnlockHighlight")
                if selected then call(g.QuestLogHighlightFrame, "Show") end
            end
        end
        if g.GetQuestLogSelection() == 0 then g.QuestLog_SetFirstValidSelection() end
        call(g.QuestFramePushQuestButton, "SetEnabled", entries > 0 and g.GetQuestLogPushable() and g.IsInGroup() or false)
    end
    defs.QuestLog_UpdateQuestDetails = function(doNotScroll)
        local panel = g.QuestLogFrame
        if not panel then return end
        local title = g.GetQuestLogTitle(g.GetQuestLogSelection()) or ""
        if g.IsCurrentQuestFailed() then title = title .. " - (" .. g.FAILED .. ")" end
        call(g.QuestLogQuestTitle, "SetText", title)
        local description, objectives = g.GetQuestLogQuestText()
        call(g.QuestLogObjectivesText, "SetText", objectives)
        if description then call(g.QuestLogQuestDescription, "SetText", description) end
        local timer = g.GetQuestLogTimeLeft()
        panel.hasTimer = timer and 1 or nil
        call(g.QuestLogTimerText, "SetShown", timer ~= nil)
        if timer then
            panel.timePassed = 0
            call(g.QuestLogTimerText, "SetText", g.TIME_REMAINING .. " " .. g.SecondsToTime(timer))
        end
        local count = g.GetNumQuestLeaderBoards()
        for i = 1, g.MAX_OBJECTIVES do
            local line = g["QuestLogObjective" .. i]
            call(line, "SetShown", i <= count)
            if i <= count then
                local text, kind, done = g.GetQuestLogLeaderBoard(i)
                if not text or text == "" then text = kind end
                call(line, "SetText", done and text .. " (" .. g.COMPLETE .. ")" or text)
            end
        end
        local required = g.GetQuestLogRequiredMoney()
        call(g.QuestLogRequiredMoneyFrame, "SetShown", required > 0)
        call(g.QuestLogRequiredMoneyText, "SetShown", required > 0)
        if required > 0 then g.MoneyFrame_Update("QuestLogRequiredMoneyFrame", required) end
        call(g.QuestLogRewardTitleText, "SetShown", g.GetNumQuestLogRewards() + g.GetNumQuestLogChoices() + g.GetQuestLogRewardMoney() > 0)
        if not doNotScroll then call(g.QuestLogDetailScrollFrameScrollBar, "SetValue", 0) end
        call(g.QuestLogDetailScrollFrame, "UpdateScrollChildRect")
    end
end

local function split(sep, text, max)
    local out, from = {}, 1
    while not max or #out < max - 1 do
        local a, b = text:find(sep, from, true)
        if not a then break end
        out[#out + 1] = text:sub(from, a - 1); from = b + 1
    end
    out[#out + 1] = text:sub(from)
    return unpack(out)
end

-- Blizzard_UIPanels_Game/Classic/ContainerFrame_Shared.lua and Mainline/ContainerFrame.lua.
-- The visible frames are authoritative, including when an addon hides one directly.
local function bagPanels(defs, era)
    local g = _G
    if era then
        function defs.ContainerFrame_UpdateAll()
            for i = 1, g.NUM_CONTAINER_FRAMES do
                local f = g["ContainerFrame"..i]
                if f:IsShown() then g.ContainerFrame_Update(f) end
            end
        end
        -- Vanilla/ContainerFrame.lua hides quest markers and has no search box.
        function defs.ContainerFrame_UpdateQuestItem(frame, index)
            local icon = g[frame:GetName().."Item"..index.."IconQuestTexture"]
            if icon then icon:Hide() end
        end
        function defs.ContainerFrame_UpdateCooldown(bag, button)
            local start, duration, enabled = g.C_Container.GetContainerItemCooldown(bag, button:GetID())
            g.CooldownFrame_Set(g[button:GetName().."Cooldown"], start, duration, enabled)
            local tint = duration > 0 and enabled == 0 and .4 or 1
            g.SetItemButtonTextureVertexColor(button, tint, tint, tint)
        end
        function defs.ContainerFrameItemButton_SetForceExtended(b, extended)
            b.ExtendedOverlay:SetShown(extended)
            b.ExtendedOverlay2:SetShown(extended)
            b.ExtendedSlot:SetShown(extended)
            if extended then
                b:GetNormalTexture():SetVertexColor(.603, .875, 1)
                if b:GetID() - 1 == g.C_Container.GetContainerNumSlots(0) then
                    b.BagStaticBottom:Show()
                    b.BagStaticTop:Show()
                    b:SetScript("OnUpdate", g.ContainerFrameItemButton_BagStatic_AnimateUpdate)
                end
            else
                b:GetNormalTexture():SetVertexColor(1, 1, 1)
                b.BagStaticBottom:Hide()
                b.BagStaticTop:Hide()
                b:SetScript("OnUpdate", nil)
            end
            b:EnableMouse(not extended)
            b.isExtended = not not extended
        end
        function defs.ContainerFrame_Update(frame)
            local id, prefix = frame:GetID(), frame:GetName().."Item"
            local owner, base = g.GameTooltip:GetOwner(), g.C_Container.GetContainerNumSlots(id)
            g.ContainerFrame_UpdateSearchBox(id, frame)
            for i = 1, frame.size do
                local b = g[prefix..i]
                local item = g.C_Container.GetContainerItemInfo(id, b:GetID()) or {}
                g.SetItemButtonTexture(b, item.iconFileID)
                g.SetItemButtonQuality(b, item.quality, item.itemID)
                g.SetItemButtonCount(b, item.stackCount)
                g.SetItemButtonDesaturated(b, item.isLocked)
                g.ContainerFrameItemButton_SetForceExtended(b, b:GetID() > base)
                g.ContainerFrame_UpdateQuestItem(frame, i, b)
                b.BattlepayItemTexture:Hide()
                b.NewItemTexture:Hide()
                b.JunkIcon:Hide()
                if item.iconFileID then
                    g.ContainerFrame_UpdateCooldown(id, b)
                    b.hasItem = 1
                else
                    g[prefix..i.."Cooldown"]:Hide()
                    b.hasItem = nil
                end
                b.readable = item.isReadable
                if owner == b then
                    if g.C_Container.GetContainerItemInfo(frame:GetID(), b:GetID()) then b:UpdateTooltip()
                    else g.GameTooltip:Hide() end
                end
                b.searchOverlay:SetShown(not not item.isFiltered)
            end
        end
    else
        function defs.ContainerFrame_UpdateAll()
            for _, frame in g.ContainerFrameUtil_EnumerateContainerFrames() do frame:UpdateIfShown() end
        end
        function defs.ContainerFrameUtil_GetItemButtonAndContainer(bag, slot)
            local frame = g.ContainerFrameUtil_GetShownFrameForID(bag)
            if frame then
                for _, button in frame:EnumerateValidItems() do
                    if button:GetBagID() == bag and button:GetID() == slot then return button, frame end
                end
            end
        end
    end
    local function combined(id)
        return not era and g.ContainerFrameSettingsManager:IsUsingCombinedBags(id)
    end
    local function shown(id)
        for i = 1, g.NUM_CONTAINER_FRAMES do
            local f = g["ContainerFrame" .. i]
            if f and f:IsShown() and f:GetID() == id then return f, i end
        end
    end
    function defs.IsBagOpen(id)
        if not era and g.ContainerFrameCombinedBags:IsShown() and id <= g.NUM_BAG_FRAMES then return true end
        local f, i = shown(id)
        if era then return i end
        return f ~= nil
    end
    function defs.GetBackpackFrame()
        if era then return (shown(0)) end
        if g.ContainerFrame1:IsShown() then return g.ContainerFrame1 end
    end
    function defs.ContainerFrame_GetOpenFrame(id)
        local last
        for i = 1, g.NUM_CONTAINER_FRAMES do
            local f = g["ContainerFrame" .. i]
            if f then
                last = f
                if not f:IsShown() and (era or id == 0 or (i > 1 and (id ~= g.Enum.BagIndex.ReagentBag or f.canUseForReagentBag))) then return f end
            end
        end
        if last then last:Hide() end
        return last
    end
    function defs.ContainerFrame_GetContainerNumSlots(id)
        if not era and id == g.KEYRING_CONTAINER then
            local n = g.GetKeyRingSize()
            return n, n
        end
        local n = g.C_Container.GetContainerNumSlots(id)
        if era then return n + (id == 0 and g.ContainerFrame1.forceExtended and 4 or 0) end
        return n + (id == 0 and not g.IsAccountSecured() and 4 or 0), n
    end
    local function open(id, force, toggle)
        if combined(id) then
            if g.IsBagOpen(id) then return end
            local f, size = g.ContainerFrameCombinedBags, 0
            for bag = 0, g.ENDING_BAG_INDEX do size = size + g.ContainerFrame_GetContainerNumSlots(bag) end
            f.size, f.shownSlots = size, size
            f:SetID(0)
            f:Show()
            return
        end
        local size = id == g.KEYRING_CONTAINER and g.GetKeyRingSize() or g.ContainerFrame_GetContainerNumSlots(id)
        if size <= 0 and not (toggle and id == g.KEYRING_CONTAINER) then return end
        local f = shown(id)
        if f and not force then return end
        f = f or g.ContainerFrame_GetOpenFrame(id)
        if not f then return end
        f.size = size
        f:SetID(id)
        if era then
            local prefix = f:GetName().."Item"
            for i = 1, size do
                local b = g[prefix..i]
                if b then b:SetID(size - i + 1) end
            end
        end
        f:Show()
    end
    local function hide(id)
        local f = combined(id) and g.ContainerFrameCombinedBags or shown(id)
        if not f or not f:IsShown() then return false end
        f:Hide()
        return true
    end
    function defs.CloseBag(id)
        local closed = hide(id)
        if not era then return closed end
    end
    function defs.CloseBackpack()
        if not era then return hide(0) end
        if not g.ContainerFrame1.backpackWasOpen then hide(0) end
    end
    local function allowed()
        if era then return g.CanOpenPanels() end
        return g.ContainerFrame_AllowedToOpenBags()
    end
    function defs.OpenBag(id, force)
        if allowed() then open(id, force) end
    end
    function defs.OpenBackpack()
        if not allowed() then return end
        if combined() then g.OpenBag(0); return end
        if era then g.ContainerFrame1.backpackWasOpen = g.IsBagOpen(0) and 1 or nil end
        if not g.GetBackpackFrame() then g.ToggleBackpack() end
    end
    function defs.ToggleBag(id)
        if era then
            if g.IsOptionFrameOpen() then return end
        elseif not allowed() or (id == g.KEYRING_CONTAINER and not g.GetCVarBool("showKeyring")) then return end
        if combined(id) then g.ToggleBackpack_Combined()
        elseif g.IsBagOpen(id) then
            if not era and id == 0 then g.CloseAllBags() else hide(id) end
        else open(id, false, true) end
    end
    function defs.ToggleBackpack()
        if era then
            if g.IsOptionFrameOpen() then return end
            if not g.IsBagOpen(0) then g.ToggleBag(0); return end
            for i = 1, g.NUM_CONTAINER_FRAMES do call(g["ContainerFrame" .. i], "Hide") end
            call(g.BackpackTokenFrame, "Hide")
        elseif allowed() then
            if combined() then g.ToggleBackpack_Combined()
            elseif g.GetBackpackFrame() then g.CloseAllBags()
            else g.ToggleBag(0) end
        end
    end
    local function lastBag() return era and g.NUM_BAG_FRAMES or g.NUM_TOTAL_BAG_FRAMES end
    local function check(any, last)
        for i = 0, last do if (not not g.IsBagOpen(i)) == any then return any end end
        if not era and last == lastBag() and g.C_ActionBar.ShouldShowKeyring() then return g.IsBagOpen(g.KEYRING_CONTAINER) end
        return not any
    end
    local function openAll(last)
        if era then g.ContainerFrame1.allBags = true end
        g.OpenBackpack()
        for i = combined() and g.NUM_BAG_FRAMES + 1 or 1, last do g.OpenBag(i) end
        if era then g.ContainerFrame1.allBags = false else g.EventRegistry:TriggerEvent("ContainerFrame.OpenAllBags") end
    end
    local function canToggleAll()
        if era then return g.UIParent:IsShown() end
        return allowed()
    end
    -- Mainline ContainerFrame and CharacterFrame. Opening only matching
    -- bags still records the owning frame, even when a match is already open.
    if not era then
        function defs.OpenAllBagsMatchingContext(frame)
            local u, count = g.ItemButtonUtil, 0
            local function checkBag(id)
                if u.GetItemContextMatchResultForContainer(id) == u.ItemContextMatchResult.Match and not g.IsBagOpen(id) then
                    g.OpenBag(id)
                    count = count + 1
                end
            end
            for id=0,g.NUM_TOTAL_BAG_FRAMES do checkBag(id) end
            if g.C_ActionBar.ShouldShowKeyring() then checkBag(g.KEYRING_CONTAINER) end
            if frame and not g.FRAME_THAT_OPENED_BAGS then g.FRAME_THAT_OPENED_BAGS = frame:GetName() end
            return count
        end
        function defs.ShowCharacterFrameIfMatchesContext()
            if g.CharacterFrame:IsShown() then return end
            local u = g.ItemButtonUtil
            for i=1,g.NUM_INVSLOTS do
                if u.GetItemContextMatchResultForPaperDollFrame(i) == u.ItemContextMatchResult.Match then
                    g.ToggleCharacter("PaperDollFrame")
                    return
                end
            end
        end
    end
    function defs.OpenAllBags(frame)
        if not canToggleAll() or check(true, lastBag()) then return end
        if frame and not g.FRAME_THAT_OPENED_BAGS then g.FRAME_THAT_OPENED_BAGS = frame:GetName() end
        openAll(lastBag())
    end
    function defs.CloseAllBags(frame)
        if frame and frame:GetName() ~= g.FRAME_THAT_OPENED_BAGS then
            if not era then return false end
            return
        end
        g.FRAME_THAT_OPENED_BAGS = nil
        local closed = g.CloseBackpack()
        for i = 1, lastBag() do closed = g.CloseBag(i) or closed end
        if not era then
            if g.C_ActionBar.ShouldShowKeyring() then closed = g.CloseBag(g.KEYRING_CONTAINER) or closed end
            g.EventRegistry:TriggerEvent("ContainerFrame.CloseAllBags")
            return closed
        end
    end
    function defs.ToggleAllBags()
        if not canToggleAll() then return end
        if not era and g.InputUtil.IsGamepadUIEnabled() then g.ToggleBackpack_Combined(); return end
        local missing = 1
        if g.IsBagOpen(0) then missing = 0; g.CloseBackpack() end
        if not era and g.IsBagOpen(g.KEYRING_CONTAINER) then missing = missing - 1; g.CloseBag(g.KEYRING_CONTAINER) end
        local function closeRange(first, last)
            for i = first, last do
                if g.C_Container.GetContainerNumSlots(i) > 0 then missing = missing + 1 end
                if g.IsBagOpen(i) then missing = missing - 1; g.CloseBag(i) end
            end
        end
        closeRange(combined() and g.ENDING_BAG_INDEX + 1 or 1, lastBag())
        if missing > 0 then openAll(lastBag())
        elseif not era then g.EventRegistry:TriggerEvent("ContainerFrame.CloseAllBags")
        elseif g.BankFrame:IsShown() then
            closeRange(lastBag() + 1, g.NUM_CONTAINER_FRAMES)
            if missing > 0 then openAll(g.NUM_CONTAINER_FRAMES) end
        end
    end
    if era then
        function defs.ContainerFrame_SetBackpackForceExtended(force)
            g.ContainerFrame1.forceExtended = force
            g.OpenBag(0, true)
        end
        return
    end
    function defs.ContainerFrame_AllowedToOpenBags()
        if g.C_GameRules.IsGameRuleActive(g.Enum.GameRule.BagsUIDisabled) then return false end
        local parent = g.FullscreenFrame or g.UIParent
        return parent:IsShown() and (parent ~= g.UIParent or g.CanOpenPanels())
    end
    -- Blizzard_SharedXML/Mainline/InputUtil.lua
    defs["InputUtil.IsGamepadUIEnabled"] = function()
        local style = g.C_InputInterfaceStyle -- an Era client after a Forever one can still see this function
        return style ~= nil and style.GetCurrentStyle() == g.Enum.InputDeviceInterfaceType.Gamepad
    end
    defs["ContainerFrameSettingsManager.SetUsingCombinedBags"] = function(self, value) self.isUsingCombinedBags = value end
    defs["ContainerFrameSettingsManager.IsUsingCombinedBags"] = function(self, id)
        if id and (id < 0 or id > g.ENDING_BAG_INDEX) then return false end
        return self.isUsingCombinedBags or g.InputUtil.IsGamepadUIEnabled()
    end
    function defs.ToggleBackpack_Combined()
        if g.IsAnyStandardHeldBagOpen() then g.ContainerFrameCombinedBags:Hide() else g.OpenBackpack() end
    end
    function defs.IsAnyBagOpen() return check(true, lastBag()) end
    function defs.IsAnyStandardHeldBagOpen() return check(true, g.NUM_BAG_FRAMES) end
    function defs.AreAllBagsOpen() return check(false, lastBag()) end
    function defs.AreAllStandardHeldBagsOpen() return check(false, g.NUM_BAG_FRAMES) end
end

-- Blizzard_ObjectAPI/{Classic,Mainline}/ContinuableContainer.lua. Install
-- together so the source sandbox cannot swallow validation and retry errors.
local function continuableContainer(defs, era)
    local group = {}
    local check = era and "CheckIfSatisifed" or "CheckIfSatisfied"
    local load = era and "ContinueWithCancelOnItemLoad" or "ContinueWithCancelOnRecordLoad"
    local cached = era and "IsItemDataCached" or "IsRecordDataCached"
    function group:Create() return _G.CreateFromMixins(self) end
    function group:GetNumOutstandingLoads() return self.numOutstanding or 0 end
    function group:AreAnyLoadsOutstanding() return self:GetNumOutstandingLoads() > 0 end
    if not era then
        function group:AddContinuables(objects)
            for _, object in pairs(objects) do self:AddContinuable(object) end
        end
    end
    function group:AddContinuable(object)
        if not self.continuables or not self.evictableObjects then
            self.continuables, self.evictableObjects = {}, {}
            self.onContinuableLoadedCallback = function(id, success)
                self.numOutstanding = self.numOutstanding - 1
                if not era and not success then
                    for i, pending in ipairs(self.evictableObjects) do
                        if pending:GetItemID() == id then table.remove(self.evictableObjects, i); break end
                    end
                end
                self[check](self)
            end
        end
        self.numOutstanding = self:GetNumOutstandingLoads() + 1
        if object:IsDataEvictable() then table.insert(self.evictableObjects, object) end
        -- Resolve the destination before loading. A synchronous callback
        -- may complete this batch and start another with different tables.
        table.insert(self.continuables, object[load](object, self.onContinuableLoadedCallback))
    end
    function group:ContinueOnLoad(callback)
        if type(callback) ~= "function" then error("Usage: ContinuableContainer:ContinueOnLoad(callbackFunction)", 2) end
        self.callbackFunction = callback
        return self[check](self)
    end
    function group:Cancel()
        local cancels = self.continuables
        if not cancels then return end
        self.continuables, self.evictableObjects = nil, nil
        if not era then self.numOutstanding = nil end
        for _, cancel in ipairs(cancels) do cancel() end
    end
    group[check] = function(self)
        if not self:AreAnyLoadsOutstanding() and self.callbackFunction and self:RecheckEvictableContinuables() then
            local callback = self.callbackFunction
            self.callbackFunction, self.continuables, self.evictableObjects = nil, nil, nil
            xpcall(callback, _G.CallErrorHandler)
            if not era then return true end
        elseif not era then return false end
    end
    function group:RecheckEvictableContinuables()
        local ready = true
        for _, object in ipairs(self.evictableObjects or {}) do
            if not object[cached](object) then
                ready = false
                self.numOutstanding = self.numOutstanding + 1
                if era then
                    -- Classic reads the global 'continuable', not the loop variable.
                    table.insert(self.continuables, _G.continuable:ContinueWithCancelOnItemLoad(self.onContinuableLoadedCallback))
                else
                    table.insert(self.continuables, object:ContinueWithCancelOnRecordLoad(self.onContinuableLoadedCallback))
                end
            end
        end
        return ready
    end
    for key, fn in pairs(group) do defs["ContinuableContainer." .. key] = fn end
end

-- SharedXML/EventUtil and LinkUtil, Settings_Shared/Blizzard_Settings and ObjectAPI/Mainline/UiMapPoint.
local function utilityHelpers(defs, era)
    local g, handles = _G, {}
    function handles:Init() self.handles = {} end
    function handles:AddHandle(handle) self.handles[#self.handles + 1] = handle end
    function handles:IsEmpty() return #self.handles == 0 end
    function handles:RegisterCallback(registry, event, callback, owner)
        self:AddHandle(registry:RegisterCallbackWithHandle(event, callback, owner))
    end
    function handles:Unregister()
        for _, handle in ipairs(self.handles) do handle:Unregister() end
        self.handles = {}
    end
    local function container(namespace, mixin)
        for name, fn in pairs(handles) do defs[mixin .. "." .. name] = fn end
        defs[namespace .. ".CreateCallbackHandleContainer"] = function()
            local group = g.CreateFromMixins(g[mixin])
            group:Init()
            return group
        end
    end
    container("EventUtil", "CallbackHandleContainerMixin")
    container("Settings", "SettingsCallbackHandleContainerMixin")
    defs["SettingsCallbackHandleContainerMixin.SetOnValueChangedCallback"] = function(self, ...)
        self:AddHandle(g.Settings.SetOnValueChangedCallback(...))
    end
    defs["LinkUtil.ExtractNydusLink"] = function(text) return string.match(text, "|H([^|]*)|h") end
    if era then return end
    local function point(mapID, position, z) return { uiMapID = mapID, position = position, z = z } end
    local function coordinates(mapID, x, y, z) return point(mapID, g.CreateVector2D(x, y), z) end
    defs["UiMapPoint.CreateFromCoordinates"] = coordinates
    defs["UiMapPoint.CreateFromVector2D"] = point
    defs["UiMapPoint.CreateFromVector3D"] = function(mapID, v) return coordinates(mapID, v.x, v.y, v.z) end
end

-- SharedXMLBase/CvarUtil and Settings_Shared/Blizzard_Setting and Blizzard_Settings.
local function settingsHelpers(defs, late, env, era)
    local g, api = _G, {}
    late.GetCVarBitfield = function(name, index) return g.C_CVar.GetCVarBitfield(name, index) end
    late.SetCVarBitfield = function(name, index, value, scriptCVar) return g.C_CVar.SetCVarBitfield(name, index, value, scriptCVar) end
    late["CVarAccessorMixin.Init"] = function(self, name, kind)
        function self:ConvertValue(v)
            if kind == "boolean" then return v and v ~= "0" end
            if kind == "number" then return tonumber(v) end
            return v ~= nil and tostring(v) or ""
        end
        function self:GetValue() return self:ConvertValue(g.GetCVar(name)) end
        function self:GetDefaultValue() return self:ConvertValue(g.GetCVarDefault(name)) end
        function self:SetValue(v)
            if type(v) ~= kind then error(("SetValue requires '%s' type"):format(kind)) end
            g.SetCVar(name, v)
        end
    end
    late.CreateCVarAccessor = function(name, kind)
        if kind ~= "boolean" and kind ~= "number" and kind ~= "string" then
            error(("CreateCVarAccessor requires 'number', 'boolean' or 'string' type. Provided '%s' type."):format(kind))
        end
        return g.CreateAndInitFromMixin(g.CVarAccessorMixin, name, kind)
    end
    function api.CreateCVarAccessorClosures(name, kind)
        local a = g.CreateCVarAccessor(name, kind)
        return function() return a:GetValue() end, function(v) a:SetValue(v) end, function() return a:GetDefaultValue() end
    end
    function api.GetCVarMask(name, enums, offset)
        local mask = 0
        for _, index in pairs(enums) do
            if index > 0 and g.GetCVarBitfield(name, index) then mask = bit.bor(mask, bit.lshift(1, index - (offset or 1))) end
        end
        return mask
    end
    late["CVarSettingMixin.TransformValue"] = function(self, v)
        if self.valueTransformer then return self.valueTransformer(v) end
        return v
    end
    late["CVarSettingMixin.NegateBoolean"] = function(self)
        assert(self.variableType == g.Settings.VarType.Boolean)
        self.valueTransformer = function(v) return not v end
    end
    -- Use the existing proxy store so pending values, callback owners and commit flags share one registry.
    defs["Settings.RegisterCVarSetting"] = function(category, variable, kind, name)
        local accessor, setting = g.CreateCVarAccessor(variable, kind)
        setting = g.Settings.RegisterProxySetting(category, variable, kind, name, nil,
            function() return setting:TransformValue(accessor:GetValue()) end,
            function(v) accessor:SetValue(setting:TransformValue(v)) end)
        setting.variableType = kind
        setting.TransformValue, setting.NegateBoolean = g.CVarSettingMixin.TransformValue, g.CVarSettingMixin.NegateBoolean
        function setting:GetDefaultValue() return self:TransformValue(accessor:GetDefaultValue()) end
        function setting:ConvertValueInternal(v) return accessor:ConvertValue(v) end
        return setting
    end
    defs["Settings.RegisterModifiedClickSetting"] = function(category, variable, name, default)
        local setting = g.Settings.RegisterProxySetting(category, variable, "string", name, default,
            function() return g.GetModifiedClick(variable) end, function(v) g.SetModifiedClick(variable, v) end)
        setting:SetCommitFlags(g.Settings.CommitFlag.SaveBindings)
        return setting
    end
    function api.CallWhenRegistered(variable, callback, owner)
        local setting = g.Settings.GetSetting(variable)
        if setting then callback(setting:GetValue()); return end
        local handle
        handle = g.Settings.SetOnValueChangedCallback(variable, function(_, first)
            handle:Unregister()
            callback(first)
        end, owner)
    end
    function api.LoadAddOnCVarWatcher(name, target)
        local function load() if era then g.UIParentLoadAddOn(target) else target() end end
        if g.Settings.GetValue(name) then load()
        else g.Settings.SetOnValueChangedCallback(name, function(_, _, v) if v then load() end end) end
    end
    function api.CreateModifiedClickOptions(tooltips, required)
        return function()
            local list = g.Settings.CreateControlTextContainer()
            for i, key in ipairs({ "ALT", "CTRL", "SHIFT", "NONE" }) do
                if i ~= 4 or not required then list:Add(key, g[key .. "_KEY"], tooltips[i]) end
            end
            return list:GetData()
        end
    end
    function api.SetupCVarCheckbox(cat, variable, label, tooltip)
        local s = g.Settings.RegisterCVarSetting(cat, variable, "boolean", label)
        return s, g.Settings.CreateCheckbox(cat, s, tooltip)
    end
    function api.SetupCVarSlider(cat, variable, options, label, tooltip)
        local s = g.Settings.RegisterCVarSetting(cat, variable, "number", label)
        return s, g.Settings.CreateSlider(cat, s, options, tooltip)
    end
    function api.SetupCVarDropdown(cat, variable, kind, options, label, tooltip)
        local s = g.Settings.RegisterCVarSetting(cat, variable, kind, label)
        return s, g.Settings.CreateDropdown(cat, s, options, tooltip)
    end
    function api.SetupModifiedClickDropdown(cat, variable, default, label, tooltips, tooltip, required)
        local options = g.Settings.CreateModifiedClickOptions(tooltips, required)
        local s = g.Settings.RegisterModifiedClickSetting(cat, variable, label, default)
        return s, g.Settings.CreateDropdown(cat, s, options, tooltip)
    end
    function api.SetupCVarColorSwatch(cat, variable, label, tooltip)
        local s = g.Settings.RegisterCVarSetting(cat, variable, "string", label)
        return s, g.Settings.CreateColorSwatch(cat, s, tooltip)
    end
    function api.WrapTooltipWithBinding(text, action)
        return function()
            local key = g.GetBindingKey(action)
            if not key or key == "" then return text end
            return text .. " (" .. g.NORMAL_FONT_COLOR:WrapTextInColorCode(g.GetBindingText(key)) .. ")"
        end
    end
    function api.InitTooltip(name, tooltip)
        g.GameTooltip_AddHighlightLine(g.SettingsTooltip, name)
        if type(tooltip) == "function" then tooltip = tooltip() end
        if tooltip then g.GameTooltip_AddNormalLine(g.SettingsTooltip, tooltip) end
    end
    function api.CreateOptionsInitTooltip(setting, name, tooltip, options, initializer)
        if era then initializer = nil end
        return function()
            if initializer and initializer.noTooltip then return end
            g.Settings.InitTooltip(name, tooltip)
            local tip, blank = g.SettingsTooltip, g.GameTooltip_AddBlankLineToTooltip
            local default, recommended, warning = setting:GetDefaultValue()
            local rows = type(options) == "function" and options() or options
            for _, option in ipairs(rows) do
                local chosen = option.value == default and option.recommend
                if option.value == default then recommended = chosen and option.label end
                if option.warning then warning = option end
                if option.tooltip or option.disabled then
                    blank(tip)
                    local labelColor = option.disabled and g.DISABLED_FONT_COLOR or g.HIGHLIGHT_FONT_COLOR
                    local line = labelColor:WrapTextInColorCode(option.label) .. ":"
                    if option.tooltip then
                        local color = option.disabled and g.DISABLED_FONT_COLOR or chosen and g.GREEN_FONT_COLOR or g.NORMAL_FONT_COLOR
                        line = line .. " " .. color:WrapTextInColorCode(option.tooltip)
                    end
                    g.GameTooltip_AddDisabledLine(tip, line)
                    if option.disabled then g.GameTooltip_AddErrorLine(tip, option.disabled) end
                end
            end
            if recommended then
                blank(tip)
                g.GameTooltip_AddHighlightLine(tip, g.VIDEO_OPTIONS_RECOMMENDED .. ": " .. g.GREEN_FONT_COLOR:WrapTextInColorCode(recommended))
            end
            if warning and warning.value == setting:GetValue() then
                blank(tip)
                g.GameTooltip_AddNormalLine(tip, g.WARNING_FONT_COLOR:WrapTextInColorCode(warning.warning))
            end
            if setting:HasCommitFlag(g.Settings.CommitFlag.ClientRestart) then
                blank(tip)
                g.GameTooltip_AddErrorLine(tip, g.VIDEO_OPTIONS_NEED_CLIENTRESTART)
            end
            if not era and setting:HasCommitFlag(g.Settings.CommitFlag.UIReload) then
                blank(tip)
                g.GameTooltip_AddErrorLine(tip, g.VIDEO_OPTIONS_NEED_UIRELOAD)
            end
            if initializer and initializer.additionalTooltipText then
                blank(tip)
                g.GameTooltip_AddColoredLine(tip, initializer.additionalTooltipText, g.GREEN_FONT_COLOR)
            end
        end
    end
    function api.CreateDropdownButton(root, option, selected, set)
        local row = root:CreateHighlightRadio(option.label, selected, set, option, option.onEnter)
        g.MenuUtil.SetElementText(row, option.text)
        return row
    end
    function api.CreateDropdownCheckbox(root, option, selected, set)
        local row = root:CreateCheckbox(option.label, selected, set, option)
        g.MenuUtil.SetElementText(row, option.text)
        if not era and option.displayCheckboxTooltip and option.tooltip then
            row:SetTooltip(function(tip)
                g.GameTooltip_SetTitle(tip, option.label)
                g.GameTooltip_AddNormalLine(tip, option.tooltip)
            end)
        end
        row:AddInitializer(function(frame) frame.leftTexture1:SetPoint("LEFT", frame, "LEFT", 4, 0) end)
        -- Both clients return an unassigned singular optionDescription here.
    end
    function api.CreateDropdownOptionInserter(_, options, initializer)
        local function mask(o) return bit.lshift(1, o.value - (o.enumValueOffset or 1)) end
        return function(setting, root)
            local s = g.Settings
            for _, option in ipairs(options()) do
                if option.controlType == s.ControlType.Radio then
                    s.CreateDropdownButton(root, option,
                        function(o) return setting:GetValue() == o.value end,
                        function(o) return setting:SetValue(o.value) end)
                elseif option.controlType == s.ControlType.Checkbox then
                    s.CreateDropdownCheckbox(root, option,
                        function(o) return bit.band(setting:GetValue(), mask(o)) ~= 0 end,
                        function(o) setting:SetValue(bit.bxor(setting:GetValue(), mask(o))) end)
                else g.assertsafe(false, "Unhandled control type %s for optionData.", tostring(option.controlType)) end
            end
            if not era and initializer and initializer.customOptionHandler then initializer.customOptionHandler(root) end
        end
    end
    function api.InitDropdown(dropdown, setting, insert, tip, initializer)
        local value = setting:GetValue()
        if value == nil then value = setting:GetValue() end
        g.assertsafe(value ~= nil, ("Missing value for setting '%s'"):format(setting:GetName()))
        dropdown:SetDefaultText(g.CUSTOM)
        local custom = not era and initializer and initializer.customMenuGenerator
        dropdown:SetupMenu(custom or function(_, root)
            root:SetGridMode(g.MenuConstants.VerticalGridDirection)
            insert(setting, root)
        end)
        dropdown:SetTooltipFunc(tip)
        dropdown:SetDefaultTooltipAnchors()
        for _, event in ipairs({ "OnEnter", "OnLeave" }) do
            dropdown:SetScript(event, function()
                g.ButtonStateBehaviorMixin[event](dropdown)
                g.DefaultTooltipMixin[event](dropdown)
            end)
        end
    end
    function api.SafeLoadBindings(which)
        if not g.C_Glue.IsOnGlueScreen() then g.LoadBindings(which) end
    end
    function api.SelectAccountBindings()
        g.LoadBindings(g.Enum.BindingSet.Account)
        g.SaveBindings(g.Enum.BindingSet.Account)
    end
    function api.SelectCharacterBindings()
        g.SaveBindings(g.Enum.BindingSet.Account)
        g.LoadBindings(g.Enum.BindingSet.Character)
        g.SaveBindings(g.Enum.BindingSet.Character)
    end
    function api.TryChangeBindingSet(check)
        if not check:GetChecked() then
            check:SetChecked(true)
            g.StaticPopup_Show("CONFIRM_DELETING_CHARACTER_SPECIFIC_BINDINGS")
            return true
        end
        g.Settings.SetValue("PROXY_CHARACTER_SPECIFIC_BINDINGS", true)
        return false
    end
    -- Blizzard_SettingsPanel and Blizzard_SettingsCategoryList. The harness does not run panel XML.
    late["SettingsCategoryListMixin.GetOrCreateGroup"] = function(self, id, order)
        for _, group in ipairs(self.groups) do if group.groupText == id then return group end end
        local group = { groupText = id, order = order or 10, categories = {} }
        table.insert(self.groups, group)
        table.sort(self.groups, function(a, b) return a.order < b.order end)
        return group
    end
    late["SettingsPanelMixin.GetCategoryList"] = function(self) return self.CategoryList end
    late["SettingsPanelMixin.GetOrCreateGroup"] = function(self, id, order) return self:GetCategoryList():GetOrCreateGroup(id, order) end
    late["SettingsPanelMixin.SetKeybindingsCategory"] = function(self, category) self.keybindingsCategory = category end
    late["SettingsPanelMixin.IsCommitInProgress"] = function(self) return self.isCommitInProgress end
    env.frames9.SettingsPanel = {
        GetCategoryList = late["SettingsPanelMixin.GetCategoryList"],
        GetOrCreateGroup = late["SettingsPanelMixin.GetOrCreateGroup"],
        SetKeybindingsCategory = late["SettingsPanelMixin.SetKeybindingsCategory"],
        IsCommitInProgress = late["SettingsPanelMixin.IsCommitInProgress"],
    }
    local after = env.after9
    env.after9 = function()
        after()
        local list = g.SettingsPanel and g.SettingsPanel.CategoryList
        if list and g.SettingsCategoryListMixin then list.GetOrCreateGroup = g.SettingsCategoryListMixin.GetOrCreateGroup end
    end
    defs["Settings.SetKeybindingsCategory"] = function(category) g.SettingsPanel:SetKeybindingsCategory(category) end
    function api.GetOrCreateSettingsGroup(id, order) g.SettingsPanel:GetOrCreateGroup(id).order = order end
    function api.IsCommitInProgress() return g.SettingsPanel:IsCommitInProgress() end
    for name, fn in pairs(api) do late["Settings." .. name] = fn end
end

-- Blizzard_SharedXML/Dump.lua and ChatFrameBase/Shared/ChatFrameSetup.lua.
-- Only inspect supplied values. The slash command's expression evaluator is separate.
local function dumpHelpers(defs)
    local g = _G
    local handlers = { function(msg) g.DEFAULT_CHAT_FRAME:AddMessage(msg) end }
    function defs.DevTools_AddMessageHandler(callback) handlers[#handlers + 1] = callback end
    local function send(_, handler, msg) handler(msg) end
    local function write(_, msg) g.secureexecuterange(handlers, send, msg) end
    local function disabled() end
    local function cache(kind)
        local field = kind .. "Cache"
        return function(self, value, name)
            local names = self[field]
            if not names then
                names = {}
                self[field] = names
                if kind == "function" or kind == "userdata" then
                    for key, v in pairs(g) do
                        if type(key) == "string" and g.canaccessvalue(v) then
                            if kind == "function" and type(v) == "function" then names[v] = "[" .. key .. "]"
                            elseif kind == "userdata" and type(v) == "table" and g.canaccesstable(v) then
                                local id = rawget(v, 0)
                                if type(id) == "userdata" then names[id] = key .. "[0]" end
                            end
                        end
                    end
                end
            end
            local old = names[value]
            if not old and name then names[value] = name end
            return old
        end
    end
    local methods = { ["function"] = "GetFunctionName", userdata = "GetUserdataName", thread = "GetThreadName", table = "GetTableName" }
    function defs.DevTools_CreateDumpContext(start)
        local ctx = { depth = 0, key = start, Write = write }
        for kind, method in pairs(methods) do
            ctx[method] = g["DEVTOOLS_USE_" .. kind:upper() .. "_CACHE"] and cache(kind) or disabled
        end
        return ctx
    end
    local function readable(v)
        return g.canaccessvalue(v) and (type(v) ~= "table" or g.canaccesstable(v))
    end
    local function literal(ctx, v, key)
        local kind = type(v)
        if not readable(v) then return "<secret " .. kind .. ">" end
        if kind == "string" then
            local max = g.DEVTOOLS_LONG_STRING_CUTOFF
            local cut = max > 0 and #v > max
            local quoted = cut and string.format("%q...+%d", v:sub(1, max), #v - max) or string.format("%q", v)
            return g.C_StringUtil.EscapeQuotedCodes(quoted)
        end
        local method = methods[kind]
        if not method then return tostring(v) end
        local name = ctx[method](ctx, v, not key and "value" or nil)
        return "<" .. kind .. (name and " " .. name or "") .. ">"
    end
    local function keyText(ctx, k)
        local max = g.DEVTOOLS_LONG_STRING_CUTOFF
        if type(k) == "string" and readable(k) and (max <= 0 or #k <= max) and k:match("^[a-zA-Z_][a-zA-Z0-9_]*$") then return k end
        return "[" .. literal(ctx, k, true) .. "]"
    end
    local emit
    local function contents(ctx, t, indent)
        local depth, path = ctx.depth, ctx.key
        ctx:GetTableName(t, path or "value")
        local count, limit = 0, g.DEVTOOLS_MAX_ENTRY_CUTOFF
        local key, value = next(t)
        while key ~= nil do
            local following, item = next(t, key)
            count = count + 1
            if limit <= 0 or count <= limit then
                local label = keyText(ctx, key)
                ctx.key = path and (path .. (label:sub(1, 1) == "[" and "" or ".") .. label) or label
                ctx.depth = depth + 1
                emit(ctx, value, indent, "|cff88ccff" .. indent .. label .. "|r=", following ~= nil and "," or "")
            end
            key, value = following, item
        end
        if limit > 0 and count > limit then ctx:Write(indent .. "|cffff0000<skipped " .. (count - limit) .. ">|r") end
        ctx.depth, ctx.key = depth, path
        return count
    end
    emit = function(ctx, v, indent, prefix, suffix)
        local body
        if type(v) == "table" and readable(v) then
            local name = ctx:GetTableName(v)
            if name then body = "|cffffcc00" .. name .. "|r"
            elseif g.DEVTOOLS_DEPTH_CUTOFF > 0 and ctx.depth >= g.DEVTOOLS_DEPTH_CUTOFF then
                body = "|cffff0000<table (too deep)>|r"
            else
                ctx:Write(prefix .. "{")
                contents(ctx, v, indent .. g.DEVTOOLS_INDENT)
                ctx:Write(indent .. "}" .. suffix)
                return
            end
        else
            body = literal(ctx, v)
            if methods[type(v)] or not readable(v) then body = "|cff88ff88" .. body .. "|r" end
        end
        ctx:Write(prefix .. body .. suffix)
    end
    function defs.DevTools_RunDump(value, ctx)
        if type(value) == "table" and readable(value) then
            if contents(ctx, value, "") == 0 and not ctx.Result then ctx:Write("empty result") end
        else emit(ctx, value, "", "", "") end
        if ctx.Result then return ctx:Result() end
    end
    function defs.DevTools_Dump(value, start)
        g.DevTools_RunDump(value, g.DevTools_CreateDumpContext(start))
    end
end

-- Blizzard_ChatFrameBase/Classic and Mainline/FloatingChatFrame.lua.
local function chatWindowSetters(defs, era)
    local g = _G
    function defs.FCFDock_SetDirty(dock) dock.isDirty = true end
    function defs.FCF_SetWindowName(f, label, skipSave)
        local id = f:GetID()
        if not label or label == "" then
            if id == 1 then label, skipSave = g.GENERAL, false
            elseif id == 2 then label, skipSave = g.COMBAT_LOG, false
            elseif id == 3 then label, skipSave = g.VOICE, false
            else label = g.CHAT_NAME_TEMPLATE:format(id) end
        else
            g.FCFDock_SetDirty(g.GENERAL_CHAT_DOCK)
        end
        f.name = label
        local whisper = f.chatType == "WHISPER" or f.chatType == "BN_WHISPER"
        if not skipSave and not whisper then
            g.SetChatWindowName(id, label)
            label = g.GetChatWindowInfo(id)
        end
        local tab = g[f:GetName() .. "Tab"]
        tab:SetText(label)
        local padding = tab.sizePadding or 0
        if not era and whisper and f.chatTarget then
            -- Mainline avoids measuring secret whisper names.
            tab.textWidth = 90 - 20 - padding
            tab.Text:SetWidth(tab.textWidth)
            tab:SetWidth(90)
        else
            g.PanelTemplates_TabResize(tab, padding)
            tab.textWidth = tab.Text:GetWidth()
        end
        if f.minFrame then f.minFrame:SetText(label) end
    end
    function defs.FCF_SetChatWindowFontSize(menu, f, size)
        f, size = f or g.FCF_GetCurrentChatFrame(), size or menu.value
        local file, _, flags = f:GetFont()
        f:SetFont(file, size, flags)
        if f == g.DEFAULT_CHAT_FRAME then
            if g.GMChatFrame then g.GMChatFrame:SetFont(file, size, flags) end
            if g.CommunitiesFrame then g.CommunitiesFrame.Chat.MessageFrame:SetFont(file, size, flags) end
        end
        g.SetChatWindowSize(f:GetID(), size)
    end
end

-- Blizzard_FrameXMLUtil Classic/Mainline MapUtil. A malformed fixture can link
-- a map back to itself. Stop at a repeated ID instead of hanging the runner.
local function worldMaps(defs, era)
    local function parents(id)
        local seen = {}
        return function()
            if not id or id == 0 or seen[id] then return end
            seen[id] = true
            local row = _G.C_Map.GetMapInfo(id)
            id = row and row.parentMapID
            return row
        end
    end
    defs["MapUtil.IsMapTypeZone"] = function(id)
        local row = _G.C_Map.GetMapInfo(id)
        return row and row.mapType == _G.Enum.UIMapType.Zone
    end
    defs["MapUtil.GetMapParentInfo"] = function(id, kind, top)
        local match
        for row in parents(id) do
            if row.mapType == kind then
                match = row
                if not top then break end
            end
        end
        return match
    end
    defs["MapUtil.ShouldMapTypeShowQuests"] = function(kind)
        local t = _G.Enum.UIMapType
        return kind ~= t.World and kind ~= t.Continent and kind ~= t.Cosmic
    end
    defs["MapUtil.ShouldShowTask"] = function(id, task)
        if era then return id == task.mapID and _G.HaveQuestData(task.questID) end
        if (task.isQuestStart and task.inProgress) or not _G.HaveQuestData(task.questID) then return false end
        if _G.C_QuestLog.IsQuestCalling(task.questID) and _G.MapUtil.IsMapTypeZone(id) then return true end
        return id == task.mapID
    end
    defs["MapUtil.FindBestAreaNameAtMouse"] = function(id, x, y)
        local ids = _G.C_MapExplorationInfo.GetExploredAreaIDsAtPosition(id, _G.CreateVector2D(x,y))
        for _, area in ipairs(ids or {}) do
            local name = _G.C_Map.GetAreaInfo(area)
            if name then return name end
        end
        return nil
    end
    defs["MapUtil.GetDisplayableMapForPlayer"] = function()
        local m = _G.C_Map
        local id, seen = m.GetBestMapForUnit("player"), {}
        while id and id ~= 0 and not seen[id] do
            if m.MapHasArt(id) then return id end
            seen[id] = true
            local row = m.GetMapInfo(id)
            id = row and row.parentMapID
        end
        return m.GetFallbackWorldMapID()
    end
    if era then
        -- Classic MapUtil declares both functions with commented-out bodies.
        defs["MapUtil.MapHasEmissaries"], defs["MapUtil.MapHasUnlockedBounties"] = mapExtensionPoint, mapExtensionPoint
        defs["MapUtil.GetRelatedBountyZoneMaps"] = function(id)
            local m, t, set, zones = _G.C_Map, _G.Enum.UIMapType, nil, {}
            for row in parents(id) do
                if row.mapType == t.Continent then
                    local candidate = m.GetBountySetIDForMap(row.mapID)
                    if candidate > 0 then set = candidate end
                elseif row.mapType == t.World then
                    if not set then break end
                    for _, continent in ipairs(m.GetMapChildrenInfo(row.mapID, t.Continent)) do
                        if m.GetBountySetIDForMap(continent.mapID) == set then
                            for _, zone in ipairs(m.GetMapChildrenInfo(continent.mapID, t.Zone, true)) do
                                zones[#zones+1] = zone.mapID
                            end
                        end
                    end
                    break
                end
            end
            return zones
        end
        return
    end
    defs["MapUtil.MapHasEmissaries"] = function(id)
        return _G.C_QuestLog.GetBountySetInfoForMapID(id) ~= nil
    end
    defs["MapUtil.MapHasUnlockedBounties"] = function(id)
        local q = _G.C_QuestLog
        local location, lock = q.GetBountySetInfoForMapID(id)
        if not location or (lock and q.IsOnQuest(lock)) then return false end
        local rows = q.GetBountiesForMapID(id)
        return rows and #rows > 0
    end
    defs["MapUtil.GetBountySetMaps"] = function(set)
        local m = _G.MapUtil
        m.bountySetMaps = m.bountySetMaps or {}
        if not m.bountySetMaps[set] then m.bountySetMaps[set] = _G.C_Map.GetBountySetMaps(set) end
        return m.bountySetMaps[set]
    end
    defs["MapUtil.GetMapCenterOnMap"] = function(id, top)
        local l,r,t,b = _G.C_Map.GetMapRectOnMap(id,top)
        if not l then return nil,nil end
        return l + (r-l)*.5, t + (b-t)*.5
    end
    defs["MapUtil.IsChildMap"] = function(id, ancestor)
        for row in parents(id) do
            if row.parentMapID and row.parentMapID == ancestor then return true end
        end
        return false
    end
    local child = {}
    defs["MapUtil.IsChildMapCached"] = function(id, ancestor)
        local key = id * 100000 + ancestor
        if child[key] == nil then child[key] = _G.MapUtil.IsChildMap(id,ancestor) end
        return child[key]
    end
    defs["MapUtil.IsOribosMap"] = function(id) return id == 1670 or id == 1671 or id == 1672 or id == 1673 end
    defs["MapUtil.IsShadowlandsZoneMap"] = function(id)
        if id == 1550 or _G.MapUtil.IsOribosMap(id) then return true end
        local kind, t = _G.C_Map.GetMapInfo(id).mapType, _G.Enum.UIMapType
        return (kind == t.Zone or kind == t.Continent) and _G.MapUtil.IsChildMap(id,1550)
    end
    defs["MapUtil.MapShouldShowWorldQuestFilters"] = function(id)
        return _G.MapUtil.MapHasEmissaries(id) or _G.MapUtil.IsShadowlandsZoneMap(id)
    end
    -- Mainline/MinimapUtil.lua. The index path always calls SetTracking.
    local function setting(id, selected)
        local f, key = _G.Enum.MinimapTrackingFilter
        if id == f.TrivialQuests then key = "PROXY_TRIVIAL_QUEST_FILTERING"
        elseif id == f.AccountCompletedQuests then key = "PROXY_ACCOUNT_COMPLETED_QUEST_FILTERING" end
        if key and _G.Settings.GetSetting(key) then _G.Settings.SetValue(key, selected) end
        return key
    end
    defs["MinimapUtil.GetFilterIndexForFilterID"] = function(id)
        for i = 1, _G.C_Minimap.GetNumTrackingTypes() do
            local filter = _G.C_Minimap.GetTrackingFilter(i)
            if filter and filter.filterID == id then return i end
        end
    end
    defs["MinimapUtil.SetTrackingFilterByFilterID"] = function(id, selected)
        if setting(id,selected) then return end
        local i = _G.MinimapUtil.GetFilterIndexForFilterID(id)
        if i then _G.C_Minimap.SetTracking(i,selected) end
    end
    defs["MinimapUtil.SetTrackingFilterByFilterIndex"] = function(i, selected)
        local filter = _G.C_Minimap.GetTrackingFilter(i)
        if filter and filter.filterID then setting(filter.filterID,selected) end
        _G.C_Minimap.SetTracking(i,selected)
    end
end

-- Blizzard_ActionBar/Shared/ActionButtonSpellAlerts.lua
local function spellAlerts(defs)
    local function parent(manager, button, kind)
        if kind == manager.SpellAlertType.AssistedCombatRotation then return button.AssistedCombatRotationFrame end
        return button
    end
    local function updateArt(manager, button)
        if manager.activeAlerts[button] ~= manager.SpellAlertType.Default or not (button.bar and button.bar.isNormalBar) then return end
        local f = button.SpellActivationAlert
        local combat = _G.AssistedCombatManager
        local alt = combat and combat:ShouldDowngradeSpellAlertForButton(button)
        f.ProcStartFlipbook:SetShown(not alt)
        f.ProcLoopFlipbook:SetShown(not alt)
        f.ProcAltGlow:SetShown(not not alt)
    end
    local listening
    local function listen(manager)
        if listening then return end
        listening = true
        local function refresh()
            manager.useAltGlow = _G.C_ActionBar.HasAssistedCombatActionButtons()
            for button in pairs(manager.activeAlerts) do updateArt(manager, button) end
        end
        for _, name in ipairs({"ActionButton.OnAssistedCombatRotationFrameChanged", "AssistedCombatManager.OnAssistedHighlightSpellChange",
                "AssistedCombatManager.OnSetUseAssistedHighlight", "AssistedCombatManager.RotationSpellsUpdated"}) do
            _G.EventRegistry:RegisterCallback(name, refresh)
        end
        _G.CVarCallbackRegistry:RegisterCallback("assistedCombatReduceHighlights", refresh)
    end
    defs["ActionButtonSpellAlertManager.HasAlert"] = function(manager, button)
        local kind = manager.activeAlerts[button]
        return not not kind, kind
    end
    defs["ActionButtonSpellAlertManager.HideAlert"] = function(manager, button)
        local kind = manager.activeAlerts[button]
        if not kind then return end
        local f = parent(manager, button, kind).SpellActivationAlert
        f:Hide()
        f.ProcStartAnim:Stop()
        f.playingAnimation = false
        manager.activeAlerts[button] = nil
    end
    defs["ActionButtonSpellAlertManager.ShowAlert"] = function(manager, button, skip)
        listen(manager)
        local kinds = manager.SpellAlertType
        local kind = button.action and _G.C_ActionBar.IsAssistedCombatAction(button.action) and kinds.AssistedCombatRotation or kinds.Default
        if manager.activeAlerts[button] == kind then return end
        manager:HideAlert(button)
        local owner = parent(manager, button, kind)
        local f = owner.SpellActivationAlert
        if not f then
            f = _G.CreateFrame("Frame", nil, owner, "ActionButtonSpellAlertTemplate")
            owner.SpellActivationAlert = f
            if owner == button then
                f:SetSize(button:GetWidth()*1.4, button:GetHeight()*1.4)
                f:SetPoint("CENTER",button,"CENTER",0,0)
            else
                f:SetAllPoints()
                f.ProcStartFlipbook:SetAtlas("OneButton_ProcStart_Flipbook")
                f.ProcLoopFlipbook:SetAtlas("OneButton_ProcLoop_Flipbook")
            end
        end
        manager.activeAlerts[button] = kind
        f:Show()
        f.playingAnimation = true
        updateArt(manager, button)
        if skip then f.ProcLoop:Play() else f.ProcStartAnim:Play() end
    end
    defs["ActionButtonSpellAlertMixin.OnLoad"] = function(f)
        f.ProcStartAnim:SetScript("OnFinished", function() f.ProcLoop:Play() end)
    end
    defs["ActionButtonSpellAlertMixin.OnHide"] = function(f)
        if f.ProcLoop:IsPlaying() then f.ProcLoop:Stop() end
    end
    defs["ActionButtonSpellAlertMixin.OnShow"] = function(f)
        if f.animationPlaying then f.ProcLoop:Play() end
    end
end

-- Forever SharedXML/InputUtil.lua and Mainline/InputUtil.lua.
local function inputTransitions(defs)
    local high, normal, connected = {}, {}, {}
    local listener
    local function dispatch(_, scheme, new, old)
        local before, after = scheme[old], scheme[new]
        local leave, enter = before and before.Uninit, after and after.Init
        if leave then leave() end
        if after and after.Setup and not after.isSetup then
            after.Setup()
            after.isSetup = true
        end
        if enter then enter(after)
        elseif not leave and scheme.Default then scheme.Default(new, old) end
    end
    local function listen()
        if listener then return end
        listener = _G.CreateFrame("Frame")
        listener:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
        listener:RegisterEvent("GAME_PAD_CONNECTED")
        listener:SetScript("OnEvent", function(_, event, ...)
            if event == "GAME_PAD_CONNECTED" then
                _G.secureexecuterange(connected, function(_, callback) callback() end)
            else
                _G.secureexecuterange(high, dispatch, ...)
                _G.secureexecuterange(normal, dispatch, ...)
            end
        end)
    end
    local function register(group)
        return function(key, default)
            listen()
            if group[key] then assert(group[key].Default == default)
            else group[key] = {Default = default} end
        end
    end
    defs["InputUtil.RegisterForInterfaceTransitions"] = register(normal)
    defs["InputUtil.RegisterForHighPrioInterfaceTransitions"] = register(high)
    defs["InputUtil.RegisterInterfaceTransitionCallback"] = function(fn)
        listen()
        normal[#normal+1] = {Default = fn}
    end
    defs["InputUtil.RegisterGamepadDeviceConnectedCallback"] = function(fn)
        listen()
        connected[#connected+1] = fn
    end
    defs["InputUtil.GetCurrentInterfaceStyle"] = function() return _G.C_InputInterfaceStyle.GetCurrentStyle() end
    defs["InputUtil.IsGamepadUISupported"] = function() return _G.C_CVar.GetCVar("InputDeviceInterfaceStyle") ~= nil end
    defs["InputUtil.IsMKBUIEnabled"] = function()
        return _G.C_InputInterfaceStyle.GetCurrentStyle() == _G.Enum.InputDeviceInterfaceType.Mkb
    end
    for name, device in pairs({MKB="Mkb", Gamepad="Gamepad"}) do
        for _, phase in ipairs({"Setup", "Init", "Uninit"}) do
            defs["InputUtil.Register"..name..phase] = function(key, fn)
                local scheme = high[key] or normal[key]
                local style = _G.Enum.InputDeviceInterfaceType[device]
                scheme[style] = scheme[style] or {isSetup=false}
                scheme[style][phase] = fn
                if phase ~= "Uninit" and style == _G.InputUtil.GetCurrentInterfaceStyle() then
                    fn()
                    if phase == "Setup" then scheme[style].isSetup = true end
                end
            end
        end
    end
    defs["InputUtil.Transition"] = function(_, scheme, new, old)
        if scheme[old] and scheme[old].Uninit then scheme[old]:Uninit() end
        if scheme[new] and scheme[new].Init then scheme[new]:Init() end
    end
    defs["InputUtil.GetCursorDelta"] = function(parent)
        local x, y = _G.GetCursorDelta()
        local scale = parent:GetEffectiveScale()
        return x / scale, y / scale
    end
    defs["InputUtil.IsMouseOver"] = function(region, ...) return region:IsMouseOver(...) end
end

-- Blizzard_FrameXMLBase/PlayerMovementFrameFader.lua. Client accepts durationSec but
-- interpolates by a fixed .1 every 60 Hz reference frame.
local function movementFader(defs)
    local g, active, pending, driver = _G, {}, {}
    local function add(to, frame, low, high, _, predicate)
        if not driver then
            driver = g.CreateFrame("Frame")
            for _, event in ipairs({ "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING", "PLAYER_IS_GLIDING_CHANGED", "PLAYER_IMPULSE_APPLIED" }) do
                driver:RegisterEvent(event)
            end
            driver:SetScript("OnEvent", function()
                for f, row in pairs(pending) do active[f], pending[f] = row, nil end
            end)
            driver:SetScript("OnUpdate", function(_, elapsed)
                local moving = g.IsPlayerMoving()
                for f, row in pairs(active) do
                    local fade = moving and (not row.predicate or row.predicate())
                    f:SetAlpha(g.DeltaLerp(f:GetAlpha(), fade and row.low or row.high, .1, elapsed))
                end
            end)
        end
        active[frame], pending[frame] = nil, nil
        to[frame] = { low = low or .5, high = high or 1, predicate = predicate }
    end
    defs["PlayerMovementFrameFader.AddFrame"] = function(...) add(active, ...) end
    defs["PlayerMovementFrameFader.AddDeferredFrame"] = function(...) add(pending, ...) end
    defs["PlayerMovementFrameFader.RemoveFrame"] = function(frame)
        if active[frame] then frame:SetAlpha(active[frame].high) end
        active[frame], pending[frame] = nil, nil
    end
end

-- Blizzard_UnitFrame/{Classic,Mainline}/UnitPowerBarAlt.lua. The source
-- sandbox calls its private power setter instead of the live fixture.
local function counterBars(defs, era)
    local g = _G
    function defs.PlayerBuffTimer_OnUpdate(bar)
        local left = bar.timerExpiration - g.GetTime()
        if left <= 0 then bar:SetScript("OnUpdate", nil); left = 0 end
        if bar.isCounter then g.CounterBar_UpdateCount(bar, math.floor(left))
        else g.UnitPowerBarAlt_SetPower(bar, left, true) end
    end
    function defs.CounterBar_GetDigit(count, first)
        return (count > 0 or first) and count % 10 or 11
    end
    function defs.CounterBar_GetNumberCoord(digit)
        local x, y = (digit % 8) / 8, math.floor(digit/8) / 2
        return x, x + .125, y, y + .5
    end
    local function setNumber(frame, value)
        frame.number:SetTexCoord(g.CounterBar_GetNumberCoord(value))
        frame.numberMask:Hide()
    end
    function defs.CounterBar_SetNumbers(bar)
        local count = bar.count
        for i = bar.startIndex, 7 do
            setNumber(bar["digit"..i], g.CounterBar_GetDigit(count, i == 1))
            count = math.floor(count/10)
        end
    end
    function defs.CounterBar_SetStyle(bar, fractional, animate, maximum)
        local path, r, green, b = g.GetUnitPowerBarTextureInfo(bar.unit, 6, bar.timerIndex)
        local function paint(texture)
            texture:SetTexture(path)
            texture:SetVertexColor(r, green, b)
        end
        for i = 1, 7 do
            local digit = bar["digit"..i]
            paint(digit.number)
            paint(digit.numberMask)
            digit:Show()
        end
        path, r, green, b = g.GetUnitPowerBarTextureInfo(bar.unit, 1, bar.timerIndex)
        bar.BG:SetTexture(path, true, not era)
        bar.BG:SetVertexColor(r, green, b)
        paint(bar.BGL); paint(bar.BGR); paint(bar.artTop); paint(bar.artBottom)
        local digits = not era and maximum == 0 and 0 or math.ceil(math.log10(maximum))
        local first = 1
        if fractional then
            local count = maximum
            for i = 1, digits + 1 do
                local value = g.CounterBar_GetDigit(count)
                setNumber(bar["digit"..i], value == 11 and 10 or value)
                count = math.floor(count/10)
            end
            first = digits + 2
        end
        for i = first + digits, 7 do bar["digit"..i]:Hide() end
        bar:SetWidth((first + digits - 1)*16)
        bar.count, bar.maxValue, bar.fractional, bar.startIndex = 0, maximum, fractional, first
        if not era then g.ManageFramePositions() end
        g.CounterBar_SetNumbers(bar)
    end
    local function styleForUnit(bar, _, maximum)
        local info = g.GetUnitPowerBarInfo(bar.unit)
        g.CounterBar_SetStyle(bar, info and info.fractionalCounter, info and info.animateNumbers, maximum)
    end
    if not era then defs.CounterBar_SetStyleForUnit = styleForUnit end
    function defs.CounterBar_SetUp(bar)
        local style = era and styleForUnit or g.CounterBar_SetStyleForUnit
        style(bar, g.unit, g.UnitPowerMax(bar.unit, g.ALTERNATE_POWER_INDEX))
        bar:RegisterEvent("UNIT_POWER_UPDATE")
        bar:RegisterEvent("UNIT_MAXPOWER")
        bar:Show()
    end
    function defs.CounterBar_UpdateCount(bar, value, immediate)
        local from, to = bar.count, math.min(value, bar.maxValue)
        if from == to then return end
        if immediate then bar.count = value; g.CounterBar_SetNumbers(bar); return end
        bar.animUp = from < to
        for i = bar.startIndex, 7 do
            local digit = bar["digit"..i]
            local old, new = g.CounterBar_GetDigit(from), g.CounterBar_GetDigit(to)
            from, to = math.floor(from/10), math.floor(to/10)
            if old ~= new then
                local mask = digit.numberMask
                digit.animTime = .2
                mask:SetHeight(0)
                mask:ClearAllPoints()
                local l, r, t, b = g.CounterBar_GetNumberCoord(new)
                local edge = bar.animUp and t or b
                mask:SetPoint(bar.animUp and "BOTTOM" or "TOP", 0, 0)
                mask:SetTexCoord(l, r, edge, edge)
                mask:Show()
            end
        end
        bar.lastOnUpdate = bar:GetScript("OnUpdate")
        bar:SetScript("OnUpdate", g.CounterBar_OnUpdate)
        bar.count = value
    end
    function defs.CounterBar_OnUpdate(bar, elapsed)
        local updating = false
        for i = 1, 7 do
            local digit = bar["digit"..i]
            if digit.animTime and digit.animTime > 0 then
                local delta = (bar.animUp and 1 or -1) * elapsed / .2 / 2
                local l, t, _, b, r = digit.number:GetTexCoord()
                digit.number:SetTexCoord(l, r, t+delta, b+delta)
                l, t, _, b, r = digit.numberMask:GetTexCoord()
                digit.numberMask:SetTexCoord(l, r, t + math.min(0, delta), b + math.max(0, delta))
                digit.numberMask:SetHeight(32 * (1 - digit.animTime/.2))
                digit.animTime = digit.animTime - elapsed
                updating = true
            end
        end
        if not updating then
            bar:SetScript("OnUpdate", bar.lastOnUpdate)
            g.CounterBar_SetNumbers(bar)
        end
    end
end

-- Blizzard_UnitFrame/Shared/CompactUnitFrame.lua and Classic/Mainline UnitFrame.lua, PlayerFrame.lua.
local function unitDisplay(late, env, era)
    local g = _G
    -- Shared/PlayerFrame.lua. Only attached cast bars move with the player.
    if not era then
        function late.GetPlayerBottomManagedFrameContainer() return g.PlayerBottomManagedFrameContainer end
    end
    function late.PlayerFrame_AdjustAttachments()
        local cast = g.PlayerCastingBarFrame
        if not cast.attachedToPlayerFrame then return end
        local bottom = era and g.PlayerFrameBottomManagedFramesContainer or g.GetPlayerBottomManagedFrameContainer()
        local scale = cast:GetScale()
        local y = 12 - (bottom:IsShown() and bottom:GetHeight() or 0)
        cast:ClearAllPoints()
        cast:SetPoint("TOPRIGHT", g.PlayerFrame, "BOTTOMRIGHT", -24/scale, y/scale)
    end
    if era then
        function late.PlayerFrame_GetHealthBar() return g.PlayerFrame.HealthBar end
        function late.PlayerFrame_GetManaBar() return g.PlayerFrame.ManaBar end
        function late.PlayerFrame_UpdatePVPTimer()
            if g.IsPVPTimerRunning() then
                g.PlayerPVPTimerText:Show()
                g.PlayerPVPTimerText.timeLeft = g.GetPVPTimer()
            else
                g.PlayerPVPTimerText:Hide()
                g.PlayerPVPTimerText.timeLeft = nil
            end
        end
        function late.PlayerFrame_UpdatePvPStatus()
            local faction, name = g.UnitFactionGroup("player")
            local free = g.UnitIsPVPFreeForAll("player")
            local icon, area = g.PlayerPVPIcon, g.PlayerPVPIconHitArea
            if free or (faction and faction ~= "Neutral" and g.UnitIsPVP("player")) then
                if not icon:IsShown() then g.PlaySound(g.SOUNDKIT.IG_PVP_UPDATE) end
                icon:SetTexture([[Interface\TargetingFrame\UI-PVP-]]..(free and "FFA" or faction))
                icon:Show()
                if free then
                    area.tooltipTitle, area.tooltipText = g.PVPFFA, g.NEWBIE_TOOLTIP_PVPFFA
                else
                    area.tooltipTitle, area.tooltipText = name, g["NEWBIE_TOOLTIP_"..faction:upper()]
                end
                area:Show()
                if not free then return end
            else
                icon:Hide()
                area:Hide()
            end
            g.PlayerPVPTimerText:Hide()
            g.PlayerPVPTimerText.timeLeft = nil
        end
    else
        -- Mainline accessors and Camelot/PlayerFrame.lua visual overrides.
        local function main() return g.PlayerFrame.PlayerFrameContent.PlayerFrameContentMain end
        function late.PlayerFrame_GetHealthBarContainer() return main().HealthBarsContainer end
        function late.PlayerFrame_GetHealthBar() return main().HealthBarsContainer.HealthBar end
        function late.PlayerFrame_GetTempMaxHealthLossBar() return main().HealthBarsContainer.PlayerFrameTempMaxHealthLoss end
        function late.PlayerFrame_GetManaBar() return main().ManaBarArea.ManaBar end
        function late.PlayerFrame_GetAlternatePowerBar() return g.PlayerFrame.activeAlternatePowerBar end
        function late.PlayerFrame_CanPlayPVPUpdateSound() return not main().PvpBackgroundIcon:IsShown() end
        function late.PlayerFrame_GetPvPIndicatorElements() return {pvpIcon=main().PvpBackgroundIcon} end
        function late.PlayerFrame_UpdatePvPTimerText(info)
            if info.isFreeForAll or not info.showPvPIcon then
                g.PlayerPVPTimerText:Hide()
                g.PlayerPVPTimerText.timeLeft = nil
            end
        end
        function late.PlayerFrame_UpdatePvPStatus()
            local elements = g.PlayerFrame_GetPvPIndicatorElements()
            local info = g.UnitFrameUtil.GetUnitPvPIndicatorDisplayInfo("player", true)
            g.UnitFrameUtil.UpdateUnitPvPIndicator(elements, "player", true)
            g.PlayerFrame_UpdatePvPTimerText(info, elements)
            return info
        end
        local atlas = "UI-HUD-UnitFrame-Player-PortraitOn-"
        function late.PlayerFrame_UpdateFlashTextureVisuals()
            local flash = g.PlayerFrame.PlayerFrameContainer.FrameFlash
            flash:SetAtlas(atlas..(g.PlayerFrame_GetAlternatePowerBar() and "ClassResource-InCombat" or "InCombat"), g.TextureKitConstants.UseAtlasSize)
            flash:SetPoint("CENTER", flash:GetParent(), "CENTER", 0, 0)
        end
        function late.PlayerFrame_UpdateStatusTextureVisuals()
            local status = main().StatusTexture
            status:SetAtlas(atlas.."Status", g.TextureKitConstants.UseAtlasSize)
            status:SetPoint("TOPLEFT", g.PlayerFrame.PlayerFrameContainer.FrameFlash:GetParent(), "TOPLEFT", 17, -14)
        end
        function late.PlayerFrame_UpdateHealthBarVisuals()
            local container, bar = g.PlayerFrame_GetHealthBarContainer(), g.PlayerFrame_GetHealthBar()
            container:SetSize(124, 15)
            container:SetPoint("TOPLEFT", 87, -46)
            bar:SetHeight(20)
            bar:ClearAllPoints()
            bar:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 3)
            local mask = container.HealthBarMask
            mask:SetHeight(32)
            mask:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 6)
            mask:SetAtlas(atlas.."Bar-Health-Mask")
        end
        function late.PlayerFrame_UpdateManaBarVisuals()
            local mana = g.PlayerFrame_GetManaBar()
            mana:SetSize(124, 10)
            mana:SetPoint("TOPLEFT", 87, -61)
            mana.ManaBarMask:SetWidth(128)
            mana.ManaBarMask:SetAtlas(g.PlayerFrame_GetAlternatePowerBar() and "Unit_BarMask" or atlas.."Bar-Mana-Mask",
                g.TextureKitConstants.UseAtlasSize)
        end
    end
    function late.ShouldShowName(frame)
        local options = frame.optionTable
        if not options.displayName then return false end
        if options.displayNameByPlayerNameRules then
            local simplified = frame.IsSimplified and frame:IsSimplified() and not (frame.IsTarget and frame:IsTarget())
            if not simplified then
                if frame.forceShowUnitName and (era or not g.UnitIsGameObject(frame.unit)) then return true end
                if g.UnitShouldDisplayName(frame.unit) then return true end
            end
        end
        local focused = era and g.C_CVar.GetCVarBool or g.GetCVarBool
        if focused("UnitNameFocused") and options.displayNameWhenSelected then
            return not not g.UnitIsUnit(frame.unit, "target")
        end
        return not options.displayNameByPlayerNameRules
    end
    function late.UnitFramePortrait_Update(frame)
        if not frame.portrait then return end
        if era then
            g.SetPortraitTexture(frame.portrait, frame.unit)
            return
        end
        if g.UnitFrame_ShouldReplacePortrait(frame) then
            local _, class = g.UnitClass(frame.unit)
            local atlas = class and g.GetClassAtlas(class)
            if atlas then frame.portrait:SetAtlas(atlas); return end
        end
        g.SetPortraitTexture(frame.portrait, frame.unit, frame.disablePortraitMask)
    end
    function late.UnitFrame_UpdateTooltip(frame)
        local tip = g.GameTooltip
        g.GameTooltip_SetDefaultAnchor(tip, frame)
        if tip:SetUnit(frame.unit, frame.hideStatusOnTooltip) then
            if not era then
                g.GameTooltip_AddBlankLineToTooltip(tip)
                g.GameTooltip_AddInstructionLine(tip, g.UNIT_POPUP_RIGHT_CLICK)
                tip:Show()
            end
            frame.UpdateTooltip = g.UnitFrame_UpdateTooltip
        else
            frame.UpdateTooltip = nil
        end
        if era then g.GameTooltipTextLeft1:SetTextColor(g.GameTooltip_UnitColor(frame.unit)) end
    end
    function late.UnitFrame_OnEnter(frame)
        if era and g.GetCVar("showNewbieTips") == "1" then
            if frame == g.PlayerFrame then
                g.GameTooltip_AddNewbieTip(frame, g.PARTY_OPTIONS_LABEL, 1, 1, 1, g.NEWBIE_TOOLTIP_PARTYOPTIONS)
                return
            elseif frame == g.TargetFrame and g.UnitPlayerControlled("target")
                and not g.UnitIsUnit("target", "player") and not g.UnitIsUnit("target", "pet") then
                g.GameTooltip_AddNewbieTip(frame, g.PLAYER_OPTIONS_LABEL, 1, 1, 1, g.NEWBIE_TOOLTIP_PLAYEROPTIONS)
                return
            end
        end
        g.UnitFrame_UpdateTooltip(frame)
    end
    if era then
        -- Blizzard_UIParent/Shared/UIParent.lua and Blizzard_GameTooltip/Classic/GameTooltip.lua.
        function late.UnitHasMana(unit)
            if g.UnitPowerMax(unit, g.Enum.PowerType.Mana) > 0 then return 1 end
            return nil
        end
        function late.GameTooltip_AddNewbieTip(frame, title, r, green, b, help, skipTitle)
            local tip = g.GameTooltip
            if g.GetCVar("showNewbieTips") == "1" then
                g.GameTooltip_SetDefaultAnchor(tip, frame)
                g.GameTooltip_SetTitle(tip, title or help, g.CreateColor(r, green, b, 1), not title)
                if title then g.GameTooltip_AddNormalLine(tip, help, true) end
                tip:Show()
            elseif not skipTitle then
                tip:SetOwner(frame, "ANCHOR_RIGHT")
                tip:SetText(title, r, green, b)
            end
        end
        function late.PlayerFrame_UpdateStatus()
            local player = g.PlayerFrame
            local vehicle = g.UnitHasVehiclePlayerFrameUI("player")
            local rest = not vehicle and g.IsResting()
            local combat = not vehicle and not rest and player.inCombat
            local threat = not vehicle and not rest and not combat and player.onHateList
            local status = g.PlayerStatusTexture
            if rest or combat then
                status:SetVertexColor(1, rest and .88 or 0, rest and .25 or 0, 1)
                status:Show()
            elseif not threat then status:Hide() end
            -- Only the status glow changes on the threat-only and idle paths.
            if vehicle or rest or combat then
                g.PlayerRestGlow:SetShown(rest)
                g.PlayerAttackGlow:SetShown(combat)
            end
            g.PlayerRestIcon:SetShown(rest)
            g.PlayerAttackIcon:SetShown(combat or threat)
            g.PlayerStatusGlow:SetShown(rest or combat)
            g.PlayerAttackBackground:SetShown(combat)
        end
        return
    end
    function late.UnitFrame_ShouldReplacePortrait(frame)
        if not g.UnitIsHumanPlayer(frame.unit) then return false end
        return g.GetCVarBool(g.UnitIsUnit(frame.unit, "player") and "ReplaceMyPlayerPortrait" or "ReplaceOtherPlayerPortraits")
    end
    function late.PlayerFrame_GetPlayerFrameContentContextual()
        return g.PlayerFrame.PlayerFrameContent.PlayerFrameContentContextual
    end
    local after = env.after9
    env.after9 = function()
        after()
        -- SharedTooltipTemplates.xml and Mainline/GameTooltip.xml supply the anchor
        -- consumed by GameTooltip_SetDefaultAnchor in the configured source.
        for _, name in ipairs({"GameTooltipDefaultContainer", "SharedTooltipDefaultContainer"}) do
            local container = g[name]
            if container and not container:GetPoint(1) then
                container:SetSize(250, 150)
                container:SetPoint("BOTTOMRIGHT", g.UIParent, "BOTTOMRIGHT", -9, 85)
            end
        end
        local rest = g.PlayerFrame.PlayerFrameContent.PlayerFrameContentContextual.PlayerRestLoop
        if not rest.PlayerRestLoopAnim then
            local loop = rest:CreateAnimationGroup()
            loop:SetLooping("REPEAT")
            loop:CreateAnimation("FlipBook"):SetDuration(1.5)
            rest.PlayerRestLoopAnim = loop
        end
    end
    function late.PlayerFrame_UpdatePlayerRestLoop(state)
        local rest = g.PlayerFrame_GetPlayerFrameContentContextual().PlayerRestLoop
        rest:SetShown(state)
        if state then rest.PlayerRestLoopAnim:Play() else rest.PlayerRestLoopAnim:Stop() end
    end
    function late.PlayerFrame_UpdateStatus()
        local player = g.PlayerFrame
        local context = g.PlayerFrame_GetPlayerFrameContentContextual()
        local status = player.PlayerFrameContent.PlayerFrameContentMain.StatusTexture
        local attack = player.inCombat or player.onHateList
        local rest = not attack and g.IsResting()
        if player.inCombat or rest then
            status:SetVertexColor(1, rest and .88 or 0, rest and .25 or 0, 1)
            status:Show()
        elseif not attack then status:Hide() end
        context.AttackIcon:SetShown(attack)
        context.PlayerPortraitCornerIcon:SetShown(not attack)
        g.PlayerFrame_UpdatePlayerRestLoop(rest)
    end
end

-- Blizzard_UnitFrame/Shared/UnitFrameUtil.lua and Camelot/UnitFramePvPIndicatorStyle.lua.
local function unitHelpers(defs)
    local g, util = _G, {}
    local function wrap(v, secret)
        if secret then return g.secretwrap(v) end
        return v
    end
    local function protect(info, secret)
        if secret then for key, value in pairs(info) do info[key] = g.secretwrap(value) end end
        return info
    end
    local function methods(object, kind)
        local mt = getmetatable(object)
        local m = type(mt) == "table" and mt.__index
        if type(m) == "table" and m.IsObjectType and m.IsObjectType(object, kind) then return m end
    end
    local function texture(m, region, value, secret, useSize)
        if type(value) == "string" and g.C_Texture.GetAtlasInfo(value) then
            m.SetAtlas(region, wrap(value, secret), useSize)
            return true
        end
        m.SetTexture(region, wrap(value, secret))
    end
    local function override(map, key) return map and rawget(map, key) end
    local function pvp(unit, mercenary, map)
        local info = { prestigePortraitAtlas = "", prestigeBadgeFileDataID = 0, pvpIconAtlas = "",
            showPrestigePortrait = false, showPrestigeBadge = false, showPvPIcon = false, isFreeForAll = false }
        if g.C_GameRules.IsGameRuleActive(g.Enum.GameRule.UnitFramePvPContextualDisabled) then return info end
        local faction = g.UnitFactionGroup(unit)
        if g.UnitIsPVPFreeForAll(unit) then
            info.isFreeForAll, info.showPvPIcon = true, true
            info.pvpIconAtlas = override(map, "pvpIconFreeForAll") or "UI-HUD-UnitFrame-Player-PVP-FFAIcon"
        elseif faction and faction ~= "Neutral" and g.UnitIsPVP(unit) then
            if mercenary and g.UnitIsMercenary(unit) then faction = faction == "Horde" and "Alliance" or "Horde" end
            info.showPvPIcon = true
            info.pvpIconAtlas = override(map, "pvpIcon" .. faction) or "UI-HUD-UnitFrame-SmallCircle-" .. faction
        end
        return info
    end
    function util.GetUnitPvPIndicatorDisplayInfo(unit, mercenary, map)
        return protect(pvp(unit, mercenary, map), g.C_Secrets.ShouldUnitIdentityBeSecret(unit))
    end
    function util.UpdateUnitPvPIndicator(elements, unit, mercenary, map, size)
        local info, secret = pvp(unit, mercenary, map), g.C_Secrets.ShouldUnitIdentityBeSecret(unit)
        if type(size) == "table" then size = rawget(size, "pvpIcon") end
        if size == nil then size = true end
        for _, key in ipairs({ "prestigePortrait", "prestigeBadge", "pvpIcon" }) do
            local region = rawget(elements, key)
            local m = methods(region, "Texture")
            if m then
                local show = key == "pvpIcon" and info.showPvPIcon
                if show then texture(m, region, info.pvpIconAtlas, secret, size) end
                m.SetShown(region, wrap(show, secret))
            end
        end
    end
    local roles, editRoles = { "TANK", "HEALER", "DAMAGER" }, {}
    local raidArt = { MAINTANK = "RaidFrame-Icon-MainTank", MAINASSIST = "RaidFrame-Icon-MainAssist" }
    local function roleInfo(unit, options, key, size)
        local map, icon = rawget(options, "textureMap")
        if rawget(options, "displayVehicleRoleIcon") and g.UnitInVehicle(unit) and g.UnitHasVehicleUI(unit) then
            icon = override(map, "VEHICLE") or "RaidFrame-Icon-Vehicle"
        elseif rawget(options, "displayRaidRoleIcon") then
            local id = g.UnitInRaid(unit)
            local role = id and select(10, g.GetRaidRosterInfo(id))
            if raidArt[role] then icon = override(map, role) or raidArt[role] end
        end
        if not icon and rawget(options, "displayRoleIcon") then
            local role = g.UnitGroupRolesAssigned(unit)
            if role == "NONE" and g.EditModeManagerFrame:IsEditModeActive() then
                editRoles[key] = editRoles[key] or roles[math.random(#roles)]
                role = editRoles[key]
            end
            if role and role ~= "NONE" then icon = override(map, role) or g.GetMicroIconForRole(role) end
        end
        return { roleIconTexture = icon or "", showRoleIcon = not not icon, iconWidth = icon and size or 1 }
    end
    function util.GetUnitRoleIconDisplayInfo(unit, options)
        options = options or {}
        return protect(roleInfo(unit, options, unit, rawget(options, "iconSize")), g.C_Secrets.ShouldUnitIdentityBeSecret(unit))
    end
    function util.UpdateUnitFrameRoleIcon(frame)
        local icon, unit = rawget(frame, "roleIcon"), rawget(frame, "unit")
        local m = methods(icon, "Texture")
        if not m then return end
        local size, secret = m.GetHeight(icon), g.C_Secrets.ShouldUnitIdentityBeSecret(unit)
        local info = roleInfo(unit, rawget(frame, "optionTable") or {}, frame, size)
        if info.showRoleIcon then texture(m, icon, info.roleIconTexture, secret) end
        m.SetShown(icon, wrap(info.showRoleIcon, secret))
        m.SetSize(icon, wrap(info.iconWidth, secret), size)
    end
    -- Blizzard_SharedXMLBase/TextureUtil.lua
    defs.GetTexCoordsForOldRoleSmallCircle = function(role)
        if role == "TANK" then return 0, 19/64, 22/64, 41/64 end
        if role == "HEALER" then return 20/64, 39/64, 1/64, 20/64 end
        if role == "DAMAGER" then return 20/64, 39/64, 22/64, 41/64 end
        error("Unknown role: " .. tostring(role))
    end
    local function arena(index, map)
        local info = { hasSpec = false, specName = "", className = "", specIcon = 0, roleIconTexture = "",
            usesDefaultRoleIconTexture = false, showRoleIcon = false, barColorR = 1, barColorG = 0, barColorB = 0 }
        local id, sex = g.GetArenaOpponentSpec(index)
        if not id or id <= 0 then return info end
        local _, name, _, portrait, role, file, class = g.GetSpecializationInfoByID(id, sex)
        info.hasSpec, info.specName, info.className, info.specIcon = true, name or "", class or "", portrait or 0
        if role == "TANK" or role == "HEALER" or role == "DAMAGER" then
            local custom = override(map, role)
            info.roleIconTexture = custom or "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
            info.usesDefaultRoleIconTexture, info.showRoleIcon = not custom, true
        end
        local color = g.GetCVarBool("pvpFramesDisplayClassColor") and g.RAID_CLASS_COLORS[file]
        if color then info.barColorR, info.barColorG, info.barColorB = color.r, color.g, color.b end
        return info, role
    end
    function util.GetArenaOpponentSpecDisplayInfo(index, map)
        return protect(arena(index, map), g.C_Secrets.HasSecretRestrictions())
    end
    local function label(region, value, secret)
        local m = methods(region, "FontString")
        if m then m.SetText(region, wrap(value, secret)) end
    end
    function util.UpdateArenaOpponentSpecDisplay(elements, index, map)
        local info, role = arena(index, map)
        local secret = g.C_Secrets.HasSecretRestrictions()
        label(rawget(elements, "specNameText"), info.specName, secret)
        label(rawget(elements, "classNameText"), info.className, secret)
        local portrait, icon, bar = rawget(elements, "specPortrait"), rawget(elements, "roleIcon"), rawget(elements, "barTexture")
        local m = methods(portrait, "Texture")
        if m then m.SetTexture(portrait, wrap(info.specIcon, secret)) end
        m = methods(icon, "Texture")
        if m then
            local atlas = texture(m, icon, info.roleIconTexture, secret)
            if info.showRoleIcon then
                if info.usesDefaultRoleIconTexture then m.SetTexCoord(icon, g.GetTexCoordsForOldRoleSmallCircle(role))
                elseif not atlas then m.SetTexCoord(icon, 0, 1, 0, 1) end
            end
            m.SetSize(icon, info.showRoleIcon and 12 or 1, 12)
            m.SetShown(icon, wrap(info.showRoleIcon, secret))
        end
        m = methods(bar, "Texture")
        if m then m.SetVertexColor(bar, wrap(info.barColorR, secret), wrap(info.barColorG, secret), wrap(info.barColorB, secret)) end
        return wrap(info.hasSpec, secret)
    end
    function util.UpdateArenaOpponentSpecDisplayName(region, index, name)
        local info = arena(index)
        if not name or name == "" then name = info.specName ~= "" and info.specName or info.className end
        label(region, name, g.C_Secrets.HasSecretRestrictions())
    end
    for name, fn in pairs(util) do defs["UnitFrameUtil." .. name] = fn end
end

-- Blizzard_SharedXML/GameRulesUtil.lua, Mainline/GameRulesUtil.lua and UnitUtil.lua.
local function rulesHelpers(defs, env, era)
    local g, r, p = _G, {}, {}
    local function active(name) return g.C_GameRules.IsGameRuleActive(g.Enum.GameRule[name]) end
    function r.ShouldShowPlayerCastBar() return not active("PlayerCastBarDisabled") end
    function r.ShouldShowTargetCastBar() return g.GetCVar("showTargetCastbar") and not active("TargetCastBarDisabled") end
    function r.ShouldShowNamePlateCastBar() return g.GetCVarBool("nameplateShowCastBars") and not active("NameplateCastBarDisabled") end
    function r.ShouldShowAddOns()
        if g.C_AddOns.GetNumAddOns() <= 0 then return false end
        return g.IsTestBuild() or not active("UserAddonsDisabled")
    end
    function r.ShouldShowSplashScreen()
        if not g.C_GameRules.IsStandard() then return false end
        return g.C_SplashScreen and g.C_SplashScreen.CanViewSplashScreen() and not g.IsCharacterNewlyBoosted()
    end
    for _, tab in ipairs({ "Journeys", "Dungeons", "Raids", "ItemSets" }) do
        r["EJShouldShow" .. tab] = function() return not active("Ej" .. tab .. "Disabled") end
    end
    function r.EJShouldShowSuggestedContent() return not g.PlayerIsTimerunning() and not active("EjSuggestedContentDisabled") end
    function r.EJShouldShowTravelersLog()
        return g.C_PlayerInfo.IsTradingPostAvailable and g.C_PlayerInfo.IsTradingPostAvailable()
    end
    function r.EJShouldShowTutorials()
        return g.C_PlayerInfo.IsTutorialsTabAvailable and g.C_PlayerInfo.IsTutorialsTabAvailable()
    end
    function r.EJIsDisabled()
        if active("EncounterJournalDisabled") then return true end
        for _, tab in ipairs({ "Journeys", "TravelersLog", "SuggestedContent", "Dungeons", "Raids", "ItemSets" }) do
            if g.GameRulesUtil["EJShouldShow" .. tab]() then return false end
        end
        return true
    end
    function r.GetEffectiveMaxLevelForPlayer()
        local cap = g.PlayerIsTimerunning() and not g.IsTrialAccount() and g.GetMaxLevelForLatestExpansion() or g.GetMaxLevelForPlayerExpansion()
        return math.min(cap, g.GetMaxPlayerLevel())
    end
    -- Era UIParent.IsLevelAtEffectiveMaxLevel uses the same cap as the Forever helper.
    if era then defs.IsLevelAtEffectiveMaxLevel = function(level) return level >= g.GameRulesUtil.GetEffectiveMaxLevelForPlayer() end end
    function r.IsPlayerAtEffectiveMaxLevel() return g.UnitLevel("player") >= g.GameRulesUtil.GetEffectiveMaxLevelForPlayer() end
    function r.CanShowExperienceBar()
        return not r.IsPlayerAtEffectiveMaxLevel() and not g.IsXPUserDisabled() and not active("ExperienceBarDisabled")
    end
    function r.GetActionButtonTypeOverlayStrategy()
        if not active("ActionButtonTypeOverlayStrategy") then return g.GameRulesUtil.ActionButtonTypeOverlayStrategy.None end
        return g.C_GameRules.GetGameRuleAsFloat(g.Enum.GameRule.ActionButtonTypeOverlayStrategy)
    end
    function r.AllowBelowMinimumActionBarIcons()
        local mode = g.C_GameRules.GetActiveGameMode()
        return mode == g.Enum.GameMode.Plunderstorm or mode == g.Enum.GameMode.WoWHack
    end
    function r.GetQueueStatusModeInfo()
        local rows = g.GameRulesUtil.QueueStatusModeInfo
        return rows[g.C_GameRules.GetActiveGameMode()] or rows[g.Enum.GameMode.Standard]
    end
    function r.GetQueueStatusInfo(key) return g.GameRulesUtil.GetQueueStatusModeInfo()[key] end
    function r.GetOverrideLFGCategoryName(category)
        local title = g.GameRulesUtil.GetQueueStatusInfo(g.GameRulesUtil.QueueStatusModeKey.TitleOrCategoryCallback)
        if type(title) == "function" then return title(category) end
        return title
    end
    function r.GetActiveAccountStore() return g.GameRulesUtil.GameModeToAccountStore[g.C_GameRules.GetActiveGameMode()] end
    local callbacks = {}
    function r.RegisterSystemCallback(fn) callbacks[#callbacks + 1] = fn end
    function r.OnActiveGameModeUpdated() for _, fn in ipairs(callbacks) do fn() end end
    local after = env.after9
    env.after9 = function()
        after()
        local util, modes, registry = g.GameRulesUtil, g.Enum and g.Enum.GameMode, g.EventRegistry
        if not util then return end
        -- The census retains the keys but omits the nested mode records.
        local rows = util.QueueStatusModeInfo
        if rows and modes then
            rows[modes.Standard] = rows[modes.Standard] or { teleportOutText = g.TELEPORT_OUT_OF_DUNGEON,
                teleportInText = g.TELEPORT_TO_DUNGEON, leaveText = g.INSTANCE_PARTY_LEAVE }
            rows[modes.WoWHack] = rows[modes.WoWHack] or { titleOrCategoryCallback = g.QUEUE_STATUS_WOWHACK_TITLE,
                teleportOutText = g.QUEUE_STATUS_WOWHACK_TELEPORT_OUT, teleportInText = g.QUEUE_STATUS_WOWHACK_TELEPORT_IN,
                leaveText = g.QUEUE_STATUS_WOWHACK_LEAVE, overrideLFGLabelText = "", overrideLFGNumEncounters = 0 }
        end
        local event = "ACTIVE_GAME_MODE_UPDATED"
        if registry and registry.RegisterFrameEventAndCallback and util.OnActiveGameModeUpdated and not registry:HasRegistrantsForEvent(event) then
            registry:RegisterFrameEventAndCallback(event, util.OnActiveGameModeUpdated, util)
        end
    end
    if not era then
        for _, name in ipairs({ "ShouldOrderHallBeActive", "ShouldShowMythicPlusRating", "ShouldShowExpansionLandingPageButton",
            "ShouldShowFollowerDungeonOptionInLFG" }) do
            r[name] = function() return not g.PlayerIsTimerunning() end
        end
        function r.ScenariosEnabled() return g.PlayerGetTimerunningSeasonID() == g.Constants.TimerunningConsts.TIMERUNNING_SEASON_PANDARIA end
        -- Blizzard_TimerunningUtil distinguishes the active season from the player's own season.
        defs["TimerunningUtil.GetActiveTimerunningSeasonID"] = function()
            local get = g.C_Glue.IsOnGlueScreen() and g.GetActiveTimerunningSeasonID or g.C_TimerunningUI.GetActiveTimerunningSeasonID
            return get()
        end
        function r.IsTimerunningSeasonActive()
            local season = g.TimerunningUtil.GetActiveTimerunningSeasonID()
            return season and season ~= g.Constants.TimerunningConsts.TIMERUNNING_SEASON_NONE
        end
    end
    defs.GetPlayerGuid = function() return g.UnitGUID("player") end
    defs.IsPlayerGuid = function(id) return id == g.GetPlayerGuid() end
    defs.IsInitialSpec = function(index) return not not index and index > g.GetNumSpecializations() end
    defs.IsPlayerInitialSpec = function() return g.IsInitialSpec(g.C_SpecializationInfo.GetSpecialization()) end
    defs.GetNameAndServerNameFromGUID = function(id)
        local name, realm = select(6, g.GetPlayerInfoByGUID(id))
        return name, realm
    end
    defs.ConcatinateServerNameToPlayerName = function(id)
        local name, realm = g.GetNameAndServerNameFromGUID(id)
        if realm ~= "" then return name .. "-" .. realm end
        return name
    end
    function p.GetCurrentSpecID()
        local index = g.C_SpecializationInfo.GetSpecialization()
        if not index then return nil end
        if era then return g.C_SpecializationInfo.GetSpecializationInfo(index) end
        return (g.C_SpecializationInfo.GetSpecializationInfo(index))
    end
    function p.GetSpecName()
        local id = g.PlayerUtil.GetCurrentSpecID()
        if id then return g.PlayerUtil.GetSpecNameBySpecID(id) end
        return ""
    end
    function p.GetSpecNameBySpecID(id, sex)
        sex = sex or g.UnitSex("player")
        if sex then return select(2, g.GetSpecializationInfoByID(id, sex)) end
        return ""
    end
    function p.GetSpecIconBySpecID(id, sex)
        sex = sex or g.UnitSex("player")
        if sex then return select(4, g.GetSpecializationInfoByID(id, sex)) end
        return nil
    end
    function p.ShouldUseNativeFormInModelScene()
        local _, race = g.UnitRace("player")
        return race and race ~= "Dracthyr" and race ~= "Worgen" or g.C_UnitAuras.WantsAlteredForm("player")
    end
    function p.GetClassID() return (select(3, g.UnitClass("player"))) end
    function p.GetClassName() return (g.UnitClass("player")) end
    function p.GetClassInfo() return g.C_CreatureInfo.GetClassInfo(g.PlayerUtil.GetClassID()) end
    function p.GetClassFile() return g.PlayerUtil.GetClassInfo().classFile end
    function p.GetClassColor() return g.C_ClassColor.GetClassColor(g.PlayerUtil.GetClassFile()) end
    function p.CanUseClassTalents() return g.C_SpecializationInfo.CanPlayerUseTalentUI() and not g.IsPlayerInitialSpec() end
    function p.IsPlayerEffectivelyTank()
        if not era and g.UnitHasEffectivelyTankAura("player") then return true end
        local role = g.UnitGroupRolesAssigned("player")
        if role == "NONE" and g.GetSpecializationSystem() == g.Enum.SpecializationSystem.ChrSpecialization then
            local index = g.C_SpecializationInfo.GetSpecialization()
            return index and g.GetSpecializationRole(index) == "TANK"
        end
        return role == "TANK"
    end
    for name, fn in pairs(r) do defs["GameRulesUtil." .. name] = fn end
    for name, fn in pairs(p) do defs["PlayerUtil." .. name] = fn end
end

-- Blizzard_FrameXMLUtil/Mainline/PlayerSpellsUtil.lua. The load-on-demand addon owns the actual panel.
local function playerSpells(defs)
    local g, p = _G, {}
    local function load()
        if not g.PlayerSpellsFrame then g.PlayerSpellsFrame_LoadUI() end
        return g.PlayerSpellsFrame
    end
    local function inspect(f, unit)
        if unit then f:SetInspectUnit(unit) elseif f:IsInspecting() then f:ClearInspectUnit() end
    end
    local function show(f, tab)
        if f:TrySetTab(tab) then g.ShowUIPanel(f); return f end
    end
    local function open(tab)
        local f = load()
        if f then f:ClearInspectUnit(); return show(f, g.PlayerSpellsUtil.FrameTabs[tab]) end
    end
    function p.OpenToClassTalentsTab(unit)
        local f = load()
        if f then inspect(f, unit); show(f, g.PlayerSpellsUtil.FrameTabs.ClassTalents) end
    end
    function p.OpenToClassSpecializationsTab() open("ClassSpecializations") end
    function p.OpenToSpellBookTab() open("SpellBook") end
    function p.OpenToSpellBookTabAtSpell(id, known, toggle, reason)
        local f = open("SpellBook")
        if f then return f.SpellBookFrame:GoToSpell(id, known, toggle, reason) end
        return nil
    end
    function p:OpenToSpellBookTabAtCategory(category)
        local f = open("SpellBook")
        if f then f.SpellBookFrame:TrySetCategory(category) end
    end
    function p.ToggleSpellBookFrame(category)
        if g.DISALLOW_FRAME_TOGGLING then return end
        local f, tab = load(), g.PlayerSpellsUtil.FrameTabs.SpellBook
        if not f then return end
        if f:IsShown() and f:IsFrameTabActive(tab) and (not category or f.SpellBookFrame:IsCategoryActive(category)) then
            g.HideUIPanel(f)
        else
            inspect(f)
            if f:TrySetTab(tab) and (not category or f.SpellBookFrame:TrySetCategory(category)) then g.ShowUIPanel(f) end
        end
    end
    function p.TogglePlayerSpellsFrame(tab, unit)
        if g.DISALLOW_FRAME_TOGGLING then return false end
        local f = load()
        if not f then return false end
        if not tab and f:ShouldOpenToSpecTab() then tab = g.PlayerSpellsUtil.FrameTabs.ClassSpecializations end
        if f:IsShown() and (not tab or f:IsFrameTabActive(tab)) then g.HideUIPanel(f)
        else
            inspect(f, unit)
            if tab and not f:TrySetTab(tab) then return false end
            g.ShowUIPanel(f)
        end
        return true
    end
    function p.InspectLoadout(link)
        local f = load()
        if not f then return end
        local _, level, data = split(":", link)
        f:SetInspectString(data, tonumber(level))
        show(f, g.PlayerSpellsUtil.FrameTabs.ClassTalents)
    end
    function p.SetPlayerSpellsFrameMinimizedOnNextShow(minimized)
        local f = load()
        if f then f:SetMinimizedOnNextShow(minimized) end
    end
    function p.ToggleClassTalentFrame(unit)
        g.PlayerSpellsUtil.TogglePlayerSpellsFrame(g.PlayerSpellsUtil.FrameTabs.ClassTalents, unit)
    end
    function p.ToggleClassTalentOrSpecFrame()
        local util = g.PlayerSpellsUtil
        if not util.TogglePlayerSpellsFrame(util.FrameTabs.ClassTalents) then util.TogglePlayerSpellsFrame(util.FrameTabs.ClassSpecializations) end
    end
    defs.TogglePlayerSpellsFrame = function(tab, unit) g.PlayerSpellsUtil.TogglePlayerSpellsFrame(tab, unit) end
    for name, fn in pairs(p) do defs["PlayerSpellsUtil." .. name] = fn end
end

-- Blizzard_ActionBar/Mainline/AssistedCombatManager.lua and Shared/ActionButtonComponentTemplate.xml.
local function assistedCombat(defs, late, env)
    local g, m = _G, {}
    local function notify(event, ...) g.EventRegistry:TriggerEvent("AssistedCombatManager." .. event, ...) end
    local function cvarChanged(manager, name)
        if name == "assistedCombatIconUpdateRate" or name == "assistedCombatHighlight" then manager:ProcessCVars() end
    end
    local listening
    function m:Init()
        if not listening then
            g.EventRegistry:RegisterFrameEventAndCallback("CVAR_UPDATE", cvarChanged, self)
            listening = true
        end
        self.init = true
        self:ProcessCVars()
    end
    function m:OnSpellsChanged()
        local rotation, changed = self.rotationSpells, false
        for id in pairs(rotation) do rotation[id] = 0 end
        for _, id in ipairs(g.C_AssistedCombat.GetRotationSpells()) do
            if not rotation[id] then changed = true end
            rotation[id] = 1
        end
        for id, value in pairs(rotation) do if value == 0 then rotation[id], changed = nil, true end end
        self:SetActionSpell(g.C_AssistedCombat.GetActionSpell())
        local forms = g.GetNumShapeshiftForms() > 0
        if not changed and self.hasShapeshiftForms == forms then return end
        self.hasShapeshiftForms = forms
        if not self.init then self:Init()
        elseif self:IsAssistedHighlightActive() then self:UpdateAssistedHighlightCandidateActionButtonsList() end
        notify("RotationSpellsUpdated")
    end
    function m:SetActionSpell(id)
        if id == self.actionSpellID then return end
        self.spellDescription = nil
        if self.spellDataLoadedCancelCallback then self.spellDataLoadedCancelCallback(); self.spellDataLoadedCancelCallback = nil end
        if id then
            local spell = g.Spell:CreateFromSpellID(id)
            self.spellDataLoadedCancelCallback = spell:ContinueWithCancelOnSpellLoad(function()
                self.spellDescription = spell:GetSpellDescription(id)
                self.spellDataLoadedCancelCallback = nil
            end)
        end
        self.actionSpellID = id
        notify("OnSetActionSpell", id)
    end
    function m:HasActionSpell() return not not self.actionSpellID end
    function m:GetActionSpellID() return self.actionSpellID end
    function m:GetActionSpellDescription() return self.spellDescription end
    function m:IsRotationSpell(id) return not not self.rotationSpells[id] end
    function m:IsAssistedHighlightActive() return not not self.useAssistedHighlight end
    function m:SetCanHighlightSpellbookSpells(on)
        self.canHighlightSpellbookSpells = on
        notify("OnSetCanHighlightSpellbookSpells")
    end
    function m:ShouldHighlightSpellbookSpell(id)
        if not self.canHighlightSpellbookSpells and not self:IsAssistedHighlightActive() then return false end
        return self:IsHighlightableSpellbookSpell(id)
    end
    function m:IsHighlightableSpellbookSpell(id)
        if not id then return end
        return self:IsRotationSpell(id) and (self:IsAssistedHighlightActive() or (self:HasActionSpell() and g.C_ActionBar.HasAssistedCombatActionButtons()))
    end
    function m:ShouldDowngradeSpellAlertForButton(button)
        if not button.action then return false end
        if not self:IsAssistedHighlightActive() and not (g.GetCVarBool("assistedCombatReduceHighlights") and g.C_ActionBar.HasAssistedCombatActionButtons()) then return false end
        local kind, id, sub = g.GetActionInfo(button.action)
        return (kind == "spell" or (kind == "macro" and sub == "spell")) and self:IsRotationSpell(id)
    end
    function m:IsRecommendedAssistedHighlightButton(button)
        local frame = rawget(button, "AssistedCombatHighlightFrame")
        return self:IsAssistedHighlightActive() and frame ~= nil and frame:IsShown()
    end
    function m:ProcessCVars()
        self.updateRate = g.Clamp(tonumber(g.GetCVar("assistedCombatIconUpdateRate")), 0, 1)
        local wasActive = self.useAssistedHighlight or false
        self.useAssistedHighlight = g.GetCVarBool("assistedCombatHighlight")
        self:UpdateAssistedHighlightState(wasActive)
    end
    function m:GetUpdateRate() return self.updateRate or 0 end
    function m:OnPlayerRegenChanged()
        self.affectingCombat = g.UnitAffectingCombat("player")
        self:ForceUpdateAtEndOfFrame()
    end
    function m:OnActionButtonActionChanged(button)
        local id = self:GetActionButtonSpellForAssistedHighlight(button)
        self.assistedHighlightCandidateActionButtons[button] = id
        self:SetAssistedHighlightFrameShown(button, self.lastNextCastSpellID and id == self.lastNextCastSpellID)
        if self.hasShapeshiftForms then self:ForceUpdateAtEndOfFrame() end
    end
    function m:GetActionButtonSpellForAssistedHighlight(button)
        if not button.action then return nil end
        local kind, id, sub = g.GetActionInfo(button.action)
        if kind == "macro" then return sub == "spell" and id or 0 end
        if kind == "spell" and sub ~= "assistedcombat" and self:IsRotationSpell(id) then return id end
        return nil
    end
    function m:SetAssistedHighlightFrameShown(button, shown)
        local f = rawget(button, "AssistedCombatHighlightFrame")
        if not shown then if f then f:Hide() end; return end
        if not f then
            f = g.CreateFrame("Frame", nil, button, "ActionBarButtonAssistedCombatHighlightTemplate")
            button.AssistedCombatHighlightFrame = f
            f:SetPoint("CENTER")
            f:SetSize(45, 45)
            f:SetFrameLevel(g.MainActionBar:GetEndCapsFrameLevel() - 1)
            if not rawget(f, "Flipbook") then
                f.Flipbook = f:CreateTexture(nil, "ARTWORK")
                f.Flipbook:SetAtlas("rotationhelper_ants_flipbook")
                f.Flipbook:SetPoint("CENTER")
                f.Flipbook:SetSize(66, 66)
            end
            if not rawget(f.Flipbook, "Anim") then
                f.Flipbook.Anim = f.Flipbook:CreateAnimationGroup()
                f.Flipbook.Anim:SetLooping("REPEAT")
                f.Flipbook.Anim:CreateAnimation("FlipBook"):SetDuration(1)
            end
            f.Flipbook.Anim:Play()
            f.Flipbook.Anim:Stop()
            if not button.action then f.Flipbook:SetSize(48, 48) end
        end
        f:Show()
        if self.affectingCombat then f.Flipbook.Anim:Play() else f.Flipbook.Anim:Stop() end
    end
    function m:UpdateAllAssistedHighlightFramesForSpell(id)
        local buttons = self.assistedHighlightCandidateActionButtons
        if not buttons then return end
        local found = false
        for b, spell in pairs(buttons) do
            if spell == id then found = true end
            self:SetAssistedHighlightFrameShown(b, spell == id)
        end
        for i = 1, g.StanceBar.numForms or 0 do
            local b = g.StanceBar.actionButtons[i]
            self:SetAssistedHighlightFrameShown(b, not found and id and b.spellID == id)
        end
    end
    function m:BuildAssistedHighlightCandidateActionButtonsList()
        local buttons = {}
        self.assistedHighlightCandidateActionButtons = buttons
        g.ActionBarButtonEventsFrame:ForEachFrame(function(b) buttons[b] = self:GetActionButtonSpellForAssistedHighlight(b) end)
    end
    function m:UpdateAssistedHighlightCandidateActionButtonsList()
        local buttons = self.assistedHighlightCandidateActionButtons
        if buttons then for b in pairs(buttons) do buttons[b] = self:GetActionButtonSpellForAssistedHighlight(b) end end
    end
    function m:UpdateAssistedHighlightState(wasActive)
        local active, events = self:IsAssistedHighlightActive(), g.EventRegistry
        if active and not self.updateFrame then self.updateFrame = g.CreateFrame("Frame") end
        if active == wasActive then return end
        if active then
            self:BuildAssistedHighlightCandidateActionButtonsList()
            self:ForceUpdateAtEndOfFrame()
            self.updateFrame:SetScript("OnUpdate", function(_, elapsed) self:OnUpdate(elapsed) end)
            events:RegisterCallback("ActionButton.OnActionChanged", self.OnActionButtonActionChanged, self)
            events:RegisterFrameEventAndCallback("PLAYER_REGEN_ENABLED", self.OnPlayerRegenChanged, self)
            events:RegisterFrameEventAndCallback("PLAYER_REGEN_DISABLED", self.OnPlayerRegenChanged, self)
        else
            self:UpdateAllAssistedHighlightFramesForSpell(nil)
            self.assistedHighlightCandidateActionButtons, self.lastNextCastSpellID = nil, nil
            self.updateFrame:SetScript("OnUpdate", nil)
            events:UnregisterCallback("ActionButton.OnActionChanged", self)
            events:UnregisterFrameEventAndCallback("PLAYER_REGEN_ENABLED", self)
            events:UnregisterFrameEventAndCallback("PLAYER_REGEN_DISABLED", self)
        end
        notify("OnSetUseAssistedHighlight", active)
    end
    function m:ForceUpdateAtEndOfFrame() self.updateTimeLeft, self.lastNextCastSpellID = 0, nil end
    function m:OnUpdate(elapsed)
        self.updateTimeLeft = self.updateTimeLeft - elapsed
        if self.updateTimeLeft > 0 then return end
        self.updateTimeLeft = self:GetUpdateRate()
        local id = g.C_AssistedCombat.GetNextCastSpell(true)
        if id ~= self.lastNextCastSpellID then
            self.lastNextCastSpellID = id
            self:UpdateAllAssistedHighlightFramesForSpell(id)
            notify("OnAssistedHighlightSpellChange")
        end
    end
    function m:AddSpellTooltipLine(tip, id, overridden)
        local rotation, highlight = g.C_ActionBar.HasAssistedCombatActionButtons(), self:IsAssistedHighlightActive()
        if not rotation and not highlight then return false end
        if not self:IsRotationSpell(id) and not self:IsRotationSpell(overridden)
            and not (overridden and self:IsRotationSpell(g.C_Spell.GetOverrideSpell(overridden))) then return false end
        local text = g.ASSISTED_COMBAT_SPELL_INCLUDED
        if not rotation then text = g.ASSISTED_COMBAT_HIGHLIGHT_SPELL_INCLUDED
        elseif not highlight then text = g.ASSISTED_COMBAT_ROTATION_SPELL_INCLUDED end
        g.GameTooltip_AddColoredLine(tip, text, g.LIGHTBLUE_FONT_COLOR)
        return true
    end
    local bind = { Init = true, SetActionSpell = true, ShouldDowngradeSpellAlertForButton = true,
        IsRecommendedAssistedHighlightButton = true, SetAssistedHighlightFrameShown = true, UpdateAssistedHighlightState = true }
    for name, fn in pairs(m) do
        local target = bind[name] and defs or late
        target["AssistedCombatManager." .. name] = fn
    end
    late["ActionBarButtonEventsFrameMixin.ForEachFrame"] = function(self, fn) for _, frame in pairs(self.frames) do fn(frame) end end
    late["MainActionBarMixin.GetEndCapsFrameLevel"] = function(self) return self.EndCaps:GetFrameLevel() end
    local after = env.after9
    env.after9 = function()
        after()
        local manager = g.AssistedCombatManager
        if not manager or not manager.OnSpellsChanged or not g.ActionBarButtonEventsFrame or not g.MainActionBar then return end
        g.ActionBarButtonEventsFrame.ForEachFrame = g.ActionBarButtonEventsFrameMixin.ForEachFrame
        g.MainActionBar.GetEndCapsFrameLevel = g.MainActionBarMixin.GetEndCapsFrameLevel
        -- The captured init flag does not include live listeners. Reattach them on the first spell update.
        manager.init = nil
        g.EventRegistry:RegisterFrameEventAndCallback("SPELLS_CHANGED", manager.OnSpellsChanged, manager)
    end
end

-- Blizzard_PersonalResourceDisplay.lua and its XML children (Forever).
local function resourceDisplay(defs, env, early)
    local g, m = _G, {}
    local events = { "PLAYER_ENTERING_WORLD", "PLAYER_TALENT_UPDATE", "PLAYER_SPECIALIZATION_CHANGED" }
    local units = { "UNIT_AURA", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
        "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "PLAYER_GAINS_VEHICLE_DATA",
        "PLAYER_LOSES_VEHICLE_DATA", "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_MAX_HEALTH_MODIFIERS_CHANGED",
        "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" }
    local classes, alternate = {}, {}
    local function alt(self) return g[alternate[self.classID]] end
    function m:GetClassFrameInfo() return classes[self.classID] end
    function m:OnLoad()
        self:RegisterEvent("PLAYER_IN_COMBAT_CHANGED")
        g.CVarCallbackRegistry:RegisterCallback("nameplateShowSelf", self.UpdateShownState, self)
        g.EventRegistry:RegisterCallback("EditMode.RefreshPersonalResourceDisplay", self.OnEditModeRefreshPersonalResourceDisplay, self)
        self.defaultBarWidth = self:GetWidth()
        g.EditModeSystemMixin.OnSystemLoad(self)
    end
    function m:OnShow()
        for _, event in ipairs(events) do self:RegisterEvent(event) end
        for _, event in ipairs(units) do self:RegisterUnitEvent(event, "player") end
        self:Setup()
        self:UpdateMaxHealth()
        self:UpdateHealthPrediction()
        local spec = g.C_SpecializationInfo.GetSpecialization()
        local id, token = g.UnitPowerType("player")
        if spec ~= self.lastKnownSpec or id ~= self.powerType or token ~= self.powerToken then
            self:UpdatePowerBar()
            self:UpdateAlternatePowerBar()
            self.lastKnownSpec = spec
        else self:UpdateMaxPower() end
    end
    function m:OnHide()
        for _, event in ipairs(events) do self:UnregisterEvent(event) end
        for _, event in ipairs(units) do self:UnregisterEvent(event) end
    end
    function m:Setup()
        if self.hasBeenSetup then return end
        self.hasBeenSetup = true
        self:SetupClass()
        self:SetupHealthBar()
        self:SetupPowerBar()
        self:SetupAlternatePowerBar()
        self:SetupClassBar()
        self:UpdateFrameHeight()
        self.lastKnownSpec = g.C_SpecializationInfo.GetSpecialization()
    end
    function m:OnEditModeRefreshPersonalResourceDisplay(show)
        self:SetIsInEditMode(show)
        if show then self:HighlightSystem() else self:ClearHighlight() end
    end
    function m:SetIsInEditMode(v) self.isInEditMode = v; self:UpdateShownState() end
    function m:SetVisibleSetting(v) self.visibleSetting = v; self:UpdateShownState() end
    function m:GetVisibleSetting() return self.visibleSetting or g.Enum.PersonalResourceDisplayVisibleSetting.Always end
    function m:UpdateShownState()
        local mode, v = g.Enum.PersonalResourceDisplayVisibleSetting, self:GetVisibleSetting()
        self:SetShown(self.isInEditMode or g.C_GameRules.IsPersonalResourceDisplayEnabled() and
            (v == mode.Always or v == mode.InCombat and g.UnitAffectingCombat("player")))
    end
    function m:OnEvent(event, unit, token)
        if event == "UNIT_HEALTH" then self:UpdateHealth(); self:UpdateHealthPrediction()
        elseif event == "PLAYER_ENTERING_WORLD" then
            self:UpdateMaxHealth()
            self:UpdateHealthPrediction()
            self:UpdatePowerBar()
            self:UpdateAlternatePowerBar()
        elseif event == "UNIT_MAXHEALTH" or event == "UNIT_MAX_HEALTH_MODIFIERS_CHANGED" then
            self:UpdateMaxHealth()
            self:UpdateHealthPrediction()
        elseif event == "UNIT_HEAL_PREDICTION" or event == "UNIT_ABSORB_AMOUNT_CHANGED" or event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" then
            self:UpdateHealthPrediction()
        elseif event == "UNIT_POWER_FREQUENT" and token == self.powerToken then self:UpdatePower()
        elseif event == "UNIT_MAXPOWER" and token == self.powerToken then self:UpdateMaxPower()
        elseif event == "UNIT_DISPLAYPOWER" or event == "PLAYER_TALENT_UPDATE" then
            self:UpdatePowerBar()
            self:UpdateAlternatePowerBar()
        elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_FAILED" then
            self:UpdatePredictedPowerCost(event == "UNIT_SPELLCAST_START")
            self:UpdatePower()
        elseif event == "PLAYER_GAINS_VEHICLE_DATA" or event == "PLAYER_LOSES_VEHICLE_DATA" then self:UpdatePowerBar()
        elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
            self:UpdatePowerBar()
            self:UpdateAlternatePowerBar()
            self:UpdateFrameHeight()
            self.lastKnownSpec = g.C_SpecializationInfo.GetSpecialization()
        elseif event == "UNIT_AURA" then
            local bar = self.AlternatePowerBar
            if bar and bar.UpdateAuraState then bar:UpdateAuraState() end
        elseif event == "PLAYER_IN_COMBAT_CHANGED" then self:UpdateShownState() end
    end
    local function availablePower(self)
        if not self.predictedPowerCost then self:UpdatePredictedPowerCost(true) end
        return g.UnitPower("player", self.powerType) - self.predictedPowerCost
    end
    function m:OnUpdate()
        local value, bar = availablePower(self), self.PowerBar
        if value == self.currPowerValue or not bar:IsShown() then return end
        local old, limit = self.currPowerValue or 0, bar.FeedbackFrame:GetMaxValue()
        if limit ~= 0 and math.abs(value - old) / limit > .1 then bar.FeedbackFrame:StartFeedbackAnim(old, value) end
        if bar.FullPowerFrame.active then bar.FullPowerFrame:StartAnimIfFull(value) end
        self.currPowerValue = value
    end
    function m:SetupClass() self.classID = select(3, g.UnitClass("player")) end
    function m:HasClassInfo()
        local f = self.classFrame
        return f ~= nil and (not f.shouldShowBarFunc or not not f:shouldShowBarFunc())
    end
    function m:HasAlternatePowerBar()
        if not alt(self) then return false end
        return self.AlternatePowerBar.alternatePowerRequirementsMet
    end
    function m:SetupHealthBar()
        local c = self.HealthBarsContainer
        local h = c.healthBar
        self.healthbar, self.tempMaxHealthLossBar = h, c.TempMaxHealthLoss
        c.TempMaxHealthLoss:InitializeMaxHealthLossBar(c, h)
        h.totalAbsorb:SetTexture("Interface\\RaidFrame\\Shield-Fill")
        h.totalAbsorb.overlay = h.totalAbsorbOverlay
        h.totalAbsorbOverlay:SetTexture("Interface\\RaidFrame\\Shield-Overlay", true, true)
        h.totalAbsorbOverlay.tileSize = 32
        h.totalAbsorb:ClearAllPoints()
        h.totalAbsorbOverlay:SetAllPoints(h.totalAbsorb)
        local function glow(texture, path, side, relative, x)
            texture:SetTexture("Interface\\RaidFrame\\" .. path)
            texture:SetBlendMode("ADD")
            texture:ClearAllPoints()
            texture:SetPoint("BOTTOM" .. side, h, "BOTTOM" .. relative, x, -1)
            texture:SetPoint("TOP" .. side, h, "TOP" .. relative, x, 1)
        end
        glow(h.overAbsorbGlow, "Shield-Overshield", "LEFT", "RIGHT", -4)
        h.overAbsorbGlow:SetHeight(8)
        glow(h.overHealAbsorbGlow, "Absorb-Overabsorb", "RIGHT", "LEFT", 2)
        h.overHealAbsorbGlow:SetWidth(8)
        for _, prediction in ipairs({ h.myHealPrediction, h.otherHealPrediction }) do
            prediction:ClearAllPoints()
            prediction:SetVertexColor(0, .659, .608)
        end
    end
    function m:UpdateMaxHealth()
        self.healthbar:SetMinMaxValues(0, g.UnitHealthMax("player"))
        self:UpdateHealth()
    end
    function m:UpdateHealth()
        self.healthbar:SetValue(g.UnitHealth("player"))
        local loss = self.tempMaxHealthLossBar
        if loss and loss.initialized then loss:OnMaxHealthModifiersChanged(g.GetUnitTotalModifiedMaxHealthPercent("player")) end
    end
    function m:GetDefaultHealthColor() return g.PERSONAL_RESOURCE_DISPLAY_DEFAULT_HEALTH_COLOR end
    function m:GetDesiredHealthColor()
        return self.showClassColor and g.RAID_CLASS_COLORS[g.PlayerUtil.GetClassFile()] or self:GetDefaultHealthColor()
    end
    function m:UpdateHealthColor()
        local color = self:GetDesiredHealthColor()
        if color then self.healthbar:SetStatusBarColor(color:GetRGB()) end
    end
    -- Blizzard_UnitFrame/Shared/CompactUnitFrame.lua
    defs.CompactUnitFrameUtil_UpdateFillBar = function(frame, prev, bar, amount, fraction)
        local width = frame.healthBar:GetWidth()
        local show = width ~= 0 and amount ~= 0
        bar:SetShown(show)
        if bar.overlay then bar.overlay:SetShown(show) end
        if not show then return prev, false end
        local offset = width * (fraction or 0)
        bar:SetPoint("TOPLEFT", prev, "TOPRIGHT", offset, 0)
        bar:SetPoint("BOTTOMLEFT", prev, "BOTTOMRIGHT", offset, 0)
        local _, limit = frame.healthBar:GetMinMaxValues()
        bar:SetWidth(amount / limit * width)
        return bar, true
    end
    function m:UpdateHealthPrediction()
        local h, container = self.healthbar, self.HealthBarsContainer
        local _, limit = h:GetMinMaxValues()
        if limit <= 0 then return end
        local health = h:GetValue()
        local blocked = g.UnitGetTotalHealAbsorbs("player") or 0
        h.overHealAbsorbGlow:SetShown(blocked > health)
        blocked = math.min(blocked, health)
        local heals = math.min(g.UnitGetIncomingHeals("player") or 0, limit - health + blocked)
        local mine = math.min(g.UnitGetIncomingHeals("player", "player") or 0, heals)
        local absorb = g.UnitGetTotalAbsorbs("player") or 0
        local room = limit - health - math.max(0, heals - blocked)
        h.overAbsorbGlow:SetShown(absorb > 0 and absorb >= room)
        absorb = math.min(absorb, math.max(0, room))
        local texture, blockedBar = h:GetStatusBarTexture()
        local fill = g.CompactUnitFrameUtil_UpdateFillBar
        if blocked > heals then
            local amount = blocked - heals
            blockedBar = fill(container, texture, h.myHealAbsorb, amount, -amount / limit)
        else h.myHealAbsorb:Hide() end
        local function shadow(bar, show, side, offset)
            if not blockedBar or not show then bar:Hide(); return end
            bar:SetPoint("TOPLEFT", blockedBar, "TOP" .. side, offset, 0)
            bar:SetPoint("BOTTOMLEFT", blockedBar, "BOTTOM" .. side, offset, 0)
            bar:Show()
        end
        shadow(h.myHealAbsorbLeftShadow, heals == 0, "LEFT", 0)
        shadow(h.myHealAbsorbRightShadow, absorb > 0, "RIGHT", -8)
        local incoming = fill(container, texture, h.myHealPrediction, mine, -blocked / limit)
        incoming = fill(container, incoming, h.otherHealPrediction, heals - mine)
        fill(container, blockedBar or incoming, h.totalAbsorb, absorb)
    end
    function m:SetupPowerBar()
        local texture, bar = self.PowerBar:GetStatusBarTexture(), self.PowerBar.ManaCostPredictionBar
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", texture, "TOPRIGHT", 0, 0)
        bar:SetPoint("BOTTOMLEFT", texture, "BOTTOMRIGHT", 0, 0)
        self:UpdatePowerBar()
    end
    function m:UpdatePowerBar()
        local id, token, r, green, b = g.UnitPowerType("player")
        local bar, info = self.PowerBar
        local full = bar.FullPowerFrame
        if token then
            info = token == "MANA" and {r = .1, g = .25, b = 1} or g.PowerBarColor[token]
                or r and g.CreateColor(r, green, b) or g.PowerBarColor[id]
            bar:SetStatusBarColor(info.r, info.g, info.b)
            bar.FeedbackFrame:Initialize({r = info.r, g = info.g, b = info.b}, "player", id)
            full:SetSize(86, 6)
            full.SpikeFrame:SetSize(86, 6)
            full.PulseFrame:SetSize(86, 6)
            full.SpikeFrame.AlertSpikeStay:SetSize(30, 12)
            full.PulseFrame.YellowGlow:SetSize(20, 20)
            full.PulseFrame.SoftGlow:SetSize(20, 20)
            full:Initialize(info.fullPowerAnim)
        end
        if token ~= self.powerToken or id ~= self.powerType then
            self.powerToken, self.powerType = token, id
            full:RemoveAnims()
            self:UpdatePredictedPowerCost(true)
            local color = info and info.predictionColor or g.POWERBAR_PREDICTION_COLOR_MANA
            if bar.ManaCostPredictionBar then bar.ManaCostPredictionBar:SetVertexColor(color:GetRGBA()) end
        end
        self.currPowerValue = availablePower(self)
        self:UpdateMaxPower()
    end
    function m:UpdatePredictedPowerCost(query)
        self.predictedPowerCost = 0
        local spell = query and select(9, g.UnitCastingInfo("player"))
        if spell then
            for _, cost in pairs(g.C_Spell.GetSpellPowerCost(spell) or {}) do
                if cost.type == self.powerType then self.predictedPowerCost = cost.cost; break end
            end
        end
    end
    function m:UpdateMaxPower()
        local limit = g.UnitPowerMax("player", self.powerType)
        self.PowerBar:SetMinMaxValues(0, limit)
        self.PowerBar.FullPowerFrame:SetMaxValue(limit)
        self.PowerBar.FeedbackFrame:SetMaxValue(limit)
        self:UpdatePower()
    end
    function m:UpdatePower()
        local bar = self.PowerBar
        bar:SetValue(availablePower(self))
        local _, limit = bar:GetMinMaxValues()
        if self.predictedPowerCost == 0 or limit <= 0 then bar.ManaCostPredictionBar:Hide(); return end
        bar.ManaCostPredictionBar:SetWidth(self.predictedPowerCost / limit * bar:GetWidth())
        bar.ManaCostPredictionBar:Show()
    end
    function m:SetHealthBarHeight(v) self.HealthBarsContainer:SetHeight(v); self:UpdateFrameHeight() end
    function m:SetPowerBarHeight(v)
        self.PowerBar:SetHeight(v)
        self.AlternatePowerBar:SetHeight(v)
        self:UpdateFrameHeight()
    end
    function m:GetBarWidth() return self.barWidthPercent or 100 end
    function m:SetBarWidth(v) self.barWidthPercent = v; self:UpdateBarWidth() end
    function m:UpdateBarWidth()
        local width = self.defaultBarWidth * self:GetBarWidth() / 100
        self:SetWidth(width)
        self.HealthBarsContainer:SetWidth(width)
        self.PowerBar:SetWidth(width)
        self.AlternatePowerBar:SetWidth(width)
        self.ClassFrameContainer:SetWidth(width)
    end
    function m:GetMinimumBarPadding() return 4 end
    function m:GetBarPadding() return (self.barPadding or 0) + self:GetMinimumBarPadding() end
    local function anchor(self, bar, prev, y)
        bar:ClearAllPoints()
        bar:SetPoint("TOP", prev or self, prev and "BOTTOM" or "TOP", 0, (y or 0) - (prev and self:GetBarPadding() or 0))
    end
    function m:UpdatePowerBarAnchor() anchor(self, self.PowerBar, not self.hideHealth and self.HealthBarsContainer) end
    function m:SetBarPadding(v)
        self.barPadding = v
        self:UpdatePowerBarAnchor()
        self:UpdateAdditionalBarAnchors()
    end
    function m:SetSize(v) self:SetScale(v / 100) end
    function m:SetHideHealth(v)
        self.hideHealth = v
        self.HealthBarsContainer:SetShown(not v)
        self:UpdatePowerBarAnchor()
        self:UpdateAdditionalBarAnchors()
    end
    function m:SetHidePower(v)
        self.hidePower = v
        self.PowerBar:SetShown(not v)
        self:UpdateAdditionalBarAnchors()
    end
    function m:SetHideAltPower(v)
        self.hideAltPower = v
        self.AlternatePowerBar:SetShown(not v and self:HasAlternatePowerBar())
        self:UpdateAdditionalBarAnchors()
    end
    function m:SetHideClassInfo(v)
        self.hideClassInfo = v
        self.ClassFrameContainer:SetShown(not v and self:GetClassFrameInfo())
    end
    function m:SetShowClassColor(v) self.showClassColor = v; self:UpdateHealthColor() end
    function m:SetShowBarText(v)
        self.showBarText = v
        self.healthbar:SetForceShow(v)
        self.PowerBar:SetForceShow(v)
        self.AlternatePowerBar:SetForceShow(v)
    end
    function m:SetHideClassInfoOnPlayerFrame(v)
        g.EventRegistry:TriggerEvent("PersonalResourceDisplay.HideClassInfoOnPlayerFrameChanged", v)
    end
    local function watch(self, bar)
        local function changed() self:UpdateAdditionalBarAnchors() end
        bar:SetScript("OnShow", changed)
        bar:SetScript("OnHide", changed)
    end
    function m:SetupAlternatePowerBar()
        local bar, mixin = self.AlternatePowerBar, alt(self)
        watch(self, bar)
        if mixin then
            g.Mixin(bar, mixin)
            bar.barTextureAtlas = bar:GetStatusBarTexture():GetAtlas()
            bar:SetScript("OnUpdate", function() bar:UpdatePower() end)
            self:UpdateAlternatePowerBar()
        else
            bar.alternatePowerRequirementsMet = false
            bar:Hide()
        end
    end
    function m:UpdateAlternatePowerBar()
        if alt(self) then
            self.AlternatePowerBar:Initialize()
            self.AlternatePowerBar:SetShown(not self.hideAltPower and self:HasAlternatePowerBar())
        end
    end
    function m:SetupClassBar()
        local bar, info = self.ClassFrameContainer, self:GetClassFrameInfo()
        watch(self, bar)
        if not info then bar:Hide(); return end
        if not self.classFrame then
            local f = g.FrameUtil.CreateFrame(nil, bar, info.template)
            self.classFrame = f
            if info.updatePowerFunc then f.UpdatePower = function() info.updatePowerFunc(self.classFrame) end end
            f:SetParent(bar)
            f:SetPoint("CENTER", bar, "CENTER")
            f.ignoreFramePositionManager, f.canBeHiddenByPersonalResourceDisplay = true, false
        end
        bar.yOffset = info.yOffset or 0
        bar:SetShown(not self.hideClassInfo)
    end
    function m:UpdateAdditionalBarAnchors()
        local prev = not self.hidePower and self.PowerBar or not self.hideHealth and self.HealthBarsContainer
        local other, class = self.AlternatePowerBar, self.ClassFrameContainer
        if other:IsShown() then anchor(self, other, prev); prev = other end
        if class:IsShown() then anchor(self, class, prev, class.yOffset) end
        self:UpdateFrameHeight()
    end
    function m:GetMinimumFrameHeight() return 15 end
    function m:UpdateFrameHeight()
        local total, n = 0, 0
        local function add(bar, offset)
            total, n = total + bar:GetHeight() - (offset or 0), n + 1
        end
        if not self.hideHealth then add(self.HealthBarsContainer) end
        if not self.hidePower then add(self.PowerBar) end
        if self.AlternatePowerBar:IsShown() then add(self.AlternatePowerBar) end
        if self.ClassFrameContainer:IsShown() and self:HasClassInfo() then add(self.ClassFrameContainer, self.ClassFrameContainer.yOffset) end
        self:SetHeight(math.max(total + math.max(0, n - 1) * self:GetBarPadding(), self:GetMinimumFrameHeight()))
        if self.Selection and self.Selection:IsShown() then self.Selection:UpdateLabelVisibility() end
    end
    -- Source OnLoad leaves the public edit-mode callback unregistered.
    for name, fn in pairs(m) do
        local target = name == "OnLoad" and early or defs
        target["PersonalResourceDisplayMixin." .. name] = fn
    end
    local after = env.after9
    env.after9 = function()
        after()
        local f, mixin = g.PersonalResourceDisplayFrame, g.PersonalResourceDisplayMixin
        if not mixin or not g.Constants or not g.Constants.UICharacterClasses then return end
        local ids = g.Constants.UICharacterClasses
        local function class(name, template, offset)
            classes[ids[name]] = { template = template .. "Template", yOffset = offset }
        end
        class("Paladin", "PaladinPowerBarFrame", -14)
        class("Rogue", "RogueComboPointBar", -10)
        class("DeathKnight", "RuneFrame", -10)
        class("Mage", "MageArcaneChargesFrame", -8)
        class("Warlock", "WarlockPowerFrame", -8)
        class("Monk", "MonkHarmonyBarFrame", -8)
        class("Druid", "DruidComboPointBar", -8)
        class("Evoker", "EssencePlayerFrame", -12)
        classes[ids.Mage].updatePowerFunc = function(frame)
            local charges = g.UnitPower(frame:GetUnit(), frame.powerType, true)
            for i, button in ipairs(frame.classResourceButtonTable) do button:SetActive(i <= charges) end
        end
        for _, name in ipairs({ "DemonHunter", "Evoker", "Monk", "Priest", "Druid" }) do
            alternate[ids[name]] = name .. "AlternatePowerBarMixin"
        end
        if not f or not f.HealthBarsContainer or not f.PowerBar then return end
        -- The XML children are present in the census, without their template methods.
        local c, p = f.HealthBarsContainer, f.PowerBar
        local loss, feedback, full = c.TempMaxHealthLoss, p.FeedbackFrame, p.FullPowerFrame
        function loss:InitializeMaxHealthLossBar(container, bar)
            self.myHealthBarContainer, self.healthBar = container, bar
            self:SetFillStyle(g.Enum.StatusBarFillStyle.Reverse)
            self:SetMinMaxValues(0, 1)
            self.initialized = true
        end
        function loss:OnMaxHealthModifiersChanged(v)
            if not g.GetCVarBool("showTempMaxHealthLoss") then return end
            v = math.max(0, math.min(1, v))
            self.healthBar:SetWidth(self.myHealthBarContainer:GetWidth() * (1 - v))
            self:Show()
            self:SetValue(v)
        end
        function feedback:Initialize(info, unit, id)
            self.BarTexture:SetVertexColor(info.r, info.g, info.b)
            self.unit, self.powerType, self.maxValue, self.initialized = unit, id, g.UnitPowerMax(unit, id), true
        end
        function feedback:GetMaxValue() return self.maxValue end
        function feedback:SetMaxValue(v) self.maxValue = v end
        function feedback:StartFeedbackAnim(old, new)
            self.BarTexture:SetWidth(math.abs(new - old) * p:GetWidth() / self.maxValue)
            self.GainGlowTexture:SetShown(new > old)
            self.LossGlowTexture:SetShown(new < old)
        end
        full.GetMaxValue, full.SetMaxValue = feedback.GetMaxValue, feedback.SetMaxValue
        function full:Initialize(active) self.active = active end
        function full:RemoveAnims() self:SetAlpha(0) end
        function full:StartAnimIfFull(v) self:SetAlpha(v == self.maxValue and g.UnitAffectingCombat("player") and 1 or 0) end
        f:Hide()
        f:SetSize(200, 75)
        f.ClassFrameContainer:SetSize(200, 15)
        f.ClassFrameContainer:Hide()
        f.AlternatePowerBar:Hide()
        c:SetWidth(200)
        for _, bar in ipairs({ c.healthBar, p, f.AlternatePowerBar }) do
            bar:SetWidth(200)
            if not bar:GetStatusBarTexture() then bar:SetStatusBarTexture(bar:CreateTexture()) end
            function bar:SetForceShow(v) self.forceShow = v end
        end
        for name in pairs(m) do f[name] = mixin[name] end
        for _, script in ipairs({ "OnShow", "OnHide", "OnEvent", "OnUpdate" }) do f:SetScript(script, f[script]) end
        f:OnLoad()
        -- The census CVarCallbackRegistry does not dispatch live CVAR_UPDATE events.
        g.EventRegistry:RegisterFrameEventAndCallback("CVAR_UPDATE", function(frame, name)
            if name == "nameplateShowSelf" then frame:UpdateShownState() end
        end, f)
        f:UpdateShownState()
    end
end

-- Blizzard_FrameXMLUtil/FadingFrame and Classic/RaidWarning. Forever keeps the
-- old entry points in Deprecated_RaidWarning but routes adds through RaidWarningUtil.
local function raidNotices(defs, env, era)
    local g = _G
    function defs.FadingFrame_OnLoad(f)
        f.fadeInTime, f.holdTime, f.fadeOutTime = 0, 0, 0
        f:Hide()
    end
    function defs.FadingFrame_SetFadeInTime(f, t) f.fadeInTime = t end
    function defs.FadingFrame_SetFadeOutTime(f, t) f.fadeOutTime = t end
    function defs.FadingFrame_SetHoldTime(f, t) f.holdTime = t end
    function defs.FadingFrame_Show(f) f.startTime = g.GetTime(); f:Show() end
    function defs.FadingFrame_CopyTimes(src, dst)
        dst.fadeInTime, dst.holdTime, dst.fadeOutTime, dst.startTime = src.fadeInTime, src.holdTime, src.fadeOutTime, src.startTime
    end
    function defs.FadingFrame_GetRemainingTime(f) return f.fadeInTime + f.holdTime + f.fadeOutTime - (g.GetTime() - f.startTime) end
    function defs.FadingFrame_OnUpdate(f)
        local age = g.GetTime() - f.startTime
        local out = age - f.fadeInTime - f.holdTime
        if age < f.fadeInTime then f:SetAlpha(age / f.fadeInTime)
        elseif out < 0 then f:SetAlpha(1)
        elseif out < f.fadeOutTime then f:SetAlpha(1 - out / f.fadeOutTime)
        else f:Hide() end
    end
    local function scale(f, key, dt, low, high, up, down)
        if not f[key] then return end
        local t = f[key] + dt
        f[key] = t
        if t <= up then f:SetTextHeight(math.floor(low + (high - low) * t / up))
        elseif t <= down then f:SetTextHeight(math.floor(high - (high - low) * (t - up) / (down - up)))
        else f:SetTextHeight(low); f[key] = nil end
    end
    local function hold(t) return t and t ~= 0 and math.max(1, t - 3) or 10 end
    local function init(f, fadeIn, fadeOut)
        g.FadingFrame_OnLoad(f)
        g.FadingFrame_SetFadeInTime(f, fadeIn)
        g.FadingFrame_SetHoldTime(f, fadeIn)
        g.FadingFrame_SetFadeOutTime(f, fadeOut)
    end
    function defs.RaidNotice_FadeInit(f) init(f, 0.2, 3) end
    local after = env.after9
    if era then
        function defs.RaidNotice_SetSlot(f, text, color, height, duration)
            f:SetText(text); f:SetTextColor(color.r, color.g, color.b, 1); f:SetTextHeight(height)
            g.FadingFrame_SetHoldTime(f, duration or 10)
            g.FadingFrame_Show(f)
        end
        function defs.RaidNotice_AddMessage(f, text, color, duration)
            if not text then return end
            f:Show()
            local a, b, height = f.slot1, f.slot2, f.timings.RAID_NOTICE_MIN_HEIGHT
            if not a:IsShown() then
                f.slot1_text = text
                g.RaidNotice_SetSlot(a, text, color, height, hold(duration))
                a.scrollTime = 0
                return
            end
            if b:IsShown() and g.FadingFrame_GetRemainingTime(b) > g.FadingFrame_GetRemainingTime(a) then
                f.slot1_text = f.slot2_text
                local r, green, blue = b:GetTextColor()
                g.RaidNotice_SetSlot(a, f.slot1_text, {r=r, g=green, b=blue}, height)
                a.scrollTime = b.scrollTime
                g.FadingFrame_CopyTimes(b, a)
            end
            f.slot2_text = text
            g.RaidNotice_SetSlot(b, text, color, height, hold(duration))
            b.scrollTime = 0
        end
        function defs.RaidNotice_ClearSlot(f) f.scrollTime = nil; f:Hide() end
        function defs.RaidNotice_Clear(f) g.RaidNotice_ClearSlot(f.slot1); g.RaidNotice_ClearSlot(f.slot2) end
        function defs.RaidNotice_UpdateSlot(f, t, dt, fading)
            scale(f, "scrollTime", dt, t.RAID_NOTICE_MIN_HEIGHT, t.RAID_NOTICE_MAX_HEIGHT, t.RAID_NOTICE_SCALE_UP_TIME, t.RAID_NOTICE_SCALE_DOWN_TIME)
            if fading then g.FadingFrame_OnUpdate(f) end
        end
        function defs.RaidNotice_OnUpdate(f, dt)
            local a, b = f.slot1:IsShown(), f.slot2:IsShown()
            if a then g.RaidNotice_UpdateSlot(f.slot1, f.timings, dt, true) end
            if b then g.RaidNotice_UpdateSlot(f.slot2, f.timings, dt, true) end
            if not (a or b) then f:Hide() end
        end
        env.after9 = function()
            after()
            local f = g.RaidWarningFrame
            if f and g.RaidWarningFrameSlot1 then f.slot1, f.slot2 = g.RaidWarningFrameSlot1, g.RaidWarningFrameSlot2 end
            for _, frame in pairs({f, g.RaidBossEmoteFrame}) do
                if frame.slot1 and frame.slot2 then
                    frame:Hide()
                    g.RaidNotice_FadeInit(frame.slot1); g.RaidNotice_FadeInit(frame.slot2)
                    frame.timings = { RAID_NOTICE_MIN_HEIGHT = 20, RAID_NOTICE_MAX_HEIGHT = 30, RAID_NOTICE_SCALE_UP_TIME = 0.2, RAID_NOTICE_SCALE_DOWN_TIME = 0.4 }
                    frame:SetScript("OnUpdate", g.RaidNotice_OnUpdate)
                end
            end
        end
        return
    end
    function defs.FadingFrame_SetTextScaling(f, low, high, up, down)
        f.textScalingMinHeight, f.textScalingMaxHeight, f.textScalingUpTime, f.textScalingDownTime = low, high, up, down
    end
    function defs.FadingFrame_InitSlot(f, fadeIn, fadeOut, ...)
        init(f, fadeIn, fadeOut)
        g.FadingFrame_SetTextScaling(f, ...)
    end
    function defs.FadingFrame_GetTextScalingMinHeight(f) return f.textScalingMinHeight end
    function defs.FadingFrame_StartTextScaling(f) f.textScalingTime = 0 end
    function defs.FadingFrame_StopTextScaling(f) f.textScalingTime = nil end
    function defs.FadingFrame_CopyTextScalingTime(src, dst) dst.textScalingTime = src.textScalingTime end
    function defs.FadingFrame_UpdateTextScaling(f, dt)
        scale(f, "textScalingTime", dt, f.textScalingMinHeight, f.textScalingMaxHeight, f.textScalingUpTime, f.textScalingDownTime)
    end
    function defs.RaidNotice_UpdateSlot(f, t, dt, fading)
        if not f.textScalingMinHeight then
            g.FadingFrame_SetTextScaling(f, t.RAID_NOTICE_MIN_HEIGHT or t.minHeight, t.RAID_NOTICE_MAX_HEIGHT or t.maxHeight,
                t.RAID_NOTICE_SCALE_UP_TIME or t.scaleUpTime, t.RAID_NOTICE_SCALE_DOWN_TIME or t.scaleDownTime)
        end
        g.FadingFrame_UpdateTextScaling(f, dt)
        if fading then g.FadingFrame_OnUpdate(f) end
    end
    function defs.RaidNotice_AddMessage(_, text, color, duration) g.RaidWarningUtil.AddMessage(text, color, duration) end
    function defs.RaidNotice_Clear(f) f:ClearMessages() end
    defs["RaidWarningUtil.AddMessage"] = function(...) g.RaidWarningFrame:AddMessage(...) end
    defs["RaidWarningUtil.ClearBossEmotes"] = function() g.RaidWarningFrame:ClearMessages(g.RaidWarningUtil.MessageType.BossEmote) end
    defs["RaidWarningUtil.UpdateCenterScreenAnchors"] = function()
        local warning, debuff, emote = g.RaidWarningFrame, g.DeadlyDebuffFrame, g.PrivateRaidBossEmoteFrameAnchor
        local lowest = warning:GetLowestMessage()
        local function anchor(frame, below)
            frame:ClearAllPoints()
            frame:SetPoint("TOP", below or warning, below and "BOTTOM" or "TOP", 0, 0)
        end
        anchor(debuff, lowest)
        anchor(emote, debuff:IsShown() and debuff or lowest)
    end
    defs["GlobalRaidWarningFrameMixin.OnLayoutUpdated"] = function() g.RaidWarningUtil.UpdateCenterScreenAnchors() end
    local m = {}
    function m:GetActiveMessageCount() return self.fontStringPool:GetNumActive() end
    function m:GetSortedMessages()
        local list = {}
        for f in self.fontStringPool:EnumerateActive() do list[#list + 1] = f end
        local priority = g.RaidWarningUtil.MessageTypePriority
        table.sort(list, function(a, b)
            if priority[a.messageType] == priority[b.messageType] then return a.messageOrder < b.messageOrder end
            return priority[a.messageType] < priority[b.messageType]
        end)
        return list
    end
    function m:GetFirstMessage() return self:GetSortedMessages()[1] end
    function m:GetLowestMessage() local sorted = self:GetSortedMessages(); return sorted[#sorted] end
    function m:FindSlotToEvict(kind)
        local counts, oldest = {}, nil
        for f in self.fontStringPool:EnumerateActive() do counts[f.messageType] = (counts[f.messageType] or 0) + 1 end
        for f in self.fontStringPool:EnumerateActive() do
            if counts[f.messageType] >= self.minReservedSlots + (kind == f.messageType and 0 or 1)
                and (not oldest or f.messageOrder < oldest.messageOrder) then oldest = f end
        end
        return oldest
    end
    function m:AcquireString()
        local f, new = self.fontStringPool:Acquire()
        if new then
            f:SetWidth(self:GetWidth()); f:SetJustifyH("CENTER")
            g.FadingFrame_InitSlot(f, 0.2, 3, 20, self.maxTextHeight, 0.2, 0.4)
        end
        return f
    end
    function m:AcquireOrEvictSlot(kind)
        if self:GetActiveMessageCount() >= self.maxMessageSlots then self.fontStringPool:Release(self:FindSlotToEvict(kind)) end
        return self:AcquireString()
    end
    function m:EnforceLineLimits(newest)
        local excess = -self.maxTotalLines
        local sorted = self:GetSortedMessages()
        for _, f in ipairs(sorted) do f:SetMaxLines(0); excess = excess + f:GetNumLines() end
        for _, f in ipairs(sorted) do
            if excess <= 0 then return end
            if f ~= newest then
                local lines = f:GetNumLines()
                local trim = math.min(excess, math.max(0, lines - 1))
                if trim > 0 then f:SetMaxLines(lines - trim); excess = excess - trim end
            end
        end
        if excess > 0 then newest:SetMaxLines(math.max(1, newest:GetNumLines() - excess)) end
    end
    function m:UpdateLayout()
        local prev
        for _, f in ipairs(self:GetSortedMessages()) do
            f:ClearAllPoints()
            f:SetPoint("TOP", prev or self, prev and "BOTTOM" or "TOP")
            prev = f
        end
        if self.OnLayoutUpdated then self:OnLayoutUpdated() end
    end
    function m:AddMessage(text, color, duration, kind)
        kind = kind or g.RaidWarningUtil.MessageType.RaidWarning
        local f = self:AcquireOrEvictSlot(kind)
        f:SetText(text); f:SetTextColor(color.r, color.g, color.b, 1); f:SetTextHeight(20)
        self.messageCounter = self.messageCounter + 1
        f.messageOrder, f.messageType = self.messageCounter, kind
        g.FadingFrame_SetHoldTime(f, hold(duration)); g.FadingFrame_Show(f); g.FadingFrame_StartTextScaling(f)
        self:Show(); self:EnforceLineLimits(f); self:UpdateLayout()
    end
    function m:ClearMessages(kind)
        for _, f in ipairs(self:GetSortedMessages()) do
            if not kind or f.messageType == kind then self.fontStringPool:Release(f) end
        end
        if self:GetActiveMessageCount() == 0 then self:SetShown(self.isInEditMode or false) end
        self:UpdateLayout()
    end
    function m:OnUpdate(dt)
        local changed = false
        for _, f in ipairs(self:GetSortedMessages()) do
            g.FadingFrame_UpdateTextScaling(f, dt); g.FadingFrame_OnUpdate(f)
            if not f:IsShown() then self.fontStringPool:Release(f); changed = true end
        end
        if self:GetActiveMessageCount() == 0 then self:SetShown(self.isInEditMode or false) end
        if changed then self:UpdateLayout() end
    end
    for name, fn in pairs(m) do defs["RaidWarningFrameMixin." .. name] = fn end
    env.after9 = function()
        after()
        local f = g.RaidWarningFrame
        if not f or not g.RaidWarningFrameMixin then return end
        for name, fn in pairs(g.RaidWarningFrameMixin) do
            if env.st.installedFrom["RaidWarningFrameMixin." .. name] then f[name] = fn end
        end
        if g.GlobalRaidWarningFrameMixin then f.OnLayoutUpdated = g.GlobalRaidWarningFrameMixin.OnLayoutUpdated end
        f:Hide()
        f.maxTextHeight = f.maxTextHeight or 30
        f.fontStringPool = g.CreateFontStringPool(f, "ARTWORK", 0, "GameFontNormalHuge", function(_, slot)
            g.FadingFrame_StopTextScaling(slot)
            slot:Hide(); slot:ClearText(); slot:ClearAllPoints(); slot:SetMaxLines(0)
            slot.messageType, slot.messageOrder = nil, nil
        end)
        f:SetScript("OnUpdate", f.OnUpdate)
    end
end

-- Blizzard_Menu/MenuVariants.lua, Vanilla and Mainline overrides, MenuTemplates.lua.
local function menuControls(defs, env, era)
    local g = _G
    local after = env.after9
    env.after9 = function()
        after()
        local variants = g.MenuVariants
        if not variants then return end
        for _, name in ipairs({ "GearButtonAnchor", "CancelButtonAnchor" }) do
            local anchor = variants[name]
            if anchor and anchor.Get == env.st.generated["MenuVariants." .. name .. ".Get"] then
                variants[name] = name == "GearButtonAnchor" and g.CreateAnchor("RIGHT") or g.CreateAnchor("RIGHT", nil, "LEFT", -3, 0)
            end
        end
    end
    local function on() return g.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON end
    local function off() return g.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF end
    defs["MenuVariants.GetCheckboxCheckSoundKit"], defs["MenuVariants.GetCheckboxUncheckSoundKit"] = on, off
    defs["MenuVariants.GetDropdownOpenSoundKit"], defs["MenuVariants.GetDropdownCloseSoundKit"] = on, off
    defs["MenuVariants.GetButtonSoundKit"] = on
    defs["MenuVariants.CreateFontString"] = function(frame)
        local font = frame:AttachFontString()
        font:SetPoint("LEFT")
        font:SetHeight(20)
        return font
    end
    defs["MenuVariants.CreateDivider"] = function(frame)
        local t = frame:AttachTexture()
        t:SetPoint("LEFT")
        t:SetPoint("RIGHT")
        t:SetTexture([[Interface\Common\UI-TooltipDivider-Transparent]])
        t:SetHeight(13)
        return t
    end
    defs["MenuVariants.CreateSubmenuArrow"] = function(frame)
        local t = frame:AttachTexture()
        frame.arrow = t
        t:SetPoint("RIGHT")
        t:SetSize(16, 16)
        t:SetTexture([[Interface\ChatFrame\ChatFrameExpandArrow]])
        t:SetDrawLayer("ARTWORK")
        return t
    end
    defs["MenuVariants.CreateHighlight"] = function(frame)
        local t = frame:AttachTexture()
        frame.highlight = t
        t:SetAllPoints()
        t:SetBlendMode("ADD")
        t:SetTexture([[Interface\QuestFrame\UI-QuestTitleHighlight]])
        t:SetDrawLayer("BACKGROUND")
        t:Hide()
        return t
    end
    defs["MenuTemplates.CreateSelectionTextures"] = function(frame, selected, data, base, icon)
        local a, b = frame:AttachTexture()
        a:SetAtlas(base, true)
        if selected(data) then
            b = frame:AttachTexture()
            local layer, level = a:GetDrawLayer()
            b:SetDrawLayer(layer, (level or 0) + 1)
            b:SetAtlas(icon, true)
        end
        frame.leftTexture1, frame.leftTexture2 = a, b
        return a, b
    end
    local function label(frame, text, texture, x, y)
        local font = frame:AttachFontString()
        frame.fontString = font
        font:SetPoint("LEFT", texture, "RIGHT", x, y)
        font:SetHeight(20)
        font:SetText(text)
    end
    for _, kind in ipairs({ "Checkbox", "Radio" }) do
        local radio = kind == "Radio"
        defs["MenuVariants.Create" .. kind] = function(text, frame, selected, data)
            local a, b
            if era then
                a = frame:AttachTexture()
                frame.leftTexture1 = a
                a:SetPoint("LEFT")
                if radio then
                    a:SetAtlas(selected(data) and "common-dropdown-icon-radialtick-yellow-classic" or "common-dropdown-tickradial-classic", true)
                else
                    a:SetAtlas(selected(data) and "common-dropdown-icon-checkmark-yellow-classic-2" or nil)
                    a:SetSize(20, 20)
                end
                label(frame, text, a, 2, 0)
            elseif radio then
                a, b = g.MenuTemplates.CreateSelectionTextures(frame, selected, data,
                    "common-dropdown-tickradial", "common-dropdown-icon-radialtick-yellow")
                a:SetPoint("LEFT", -3, 0)
                if b then b:SetPoint("TOPLEFT", a, "TOPLEFT") end
                label(frame, text, a, 1, 0)
            else
                a, b = g.MenuTemplates.CreateSelectionTextures(frame, selected, data,
                    "common-dropdown-ticksquare", "common-dropdown-icon-checkmark-yellow")
                a:SetPoint("LEFT")
                if b then b:SetPoint("CENTER", a, "CENTER", 2, 1) end
                label(frame, text, a, 7, 1)
            end
            return a, b
        end
    end
    defs["MenuVariants.CreateSearchEntry"] = function(text, frame)
        local icon = frame:AttachTexture()
        frame.leftTexture1 = icon
        icon:SetAtlas("common-search-magnifyingglass", false)
        icon:SetSize(12, 12)
        icon:SetPoint("LEFT", -1, 1)
        label(frame, text, icon, 7, 0)
        frame.fontString:SetAlpha(0.5)
        return icon
    end
    defs["MenuTemplates.AttachBasicButton"] = function(parent, width, height)
        local button = parent:AttachFrame("Button")
        button:SetFrameStrata(parent:GetFrameStrata())
        button:Show()
        call(button, "SetPropagateMouseMotion", true)
        button:SetMouseClickEnabled(true)
        button:SetMouseMotionEnabled(true)
        button:SetSize(width or 16, height or 16)
        return button
    end
    defs["MenuTemplates.AttachAutoHideButton"] = function(parent, asset)
        local button = parent:AttachTemplate("WowMenuAutoHideButtonTemplate")
        button:SetFrameStrata(parent:GetFrameStrata())
        button:Hide()
        call(button, "SetPropagateMouseMotion", true)
        button:SetScript("OnLeave", function() g.MenuUtil.HideTooltipEx(button, g.GetAppropriateTooltip()) end)
        button.Texture:SetTexture(asset)
        local enter, leave = parent.OnEnter, parent.OnLeave
        parent.OnEnter = function(...)
            if enter then enter(parent, ...) end
            button:Show()
            button.Texture:Show()
        end
        parent.OnLeave = function(...)
            if leave then leave(parent, ...) end
            button:Hide()
        end
        return button
    end
    defs["MenuTemplates.AttachUtilityButton"] = function(parent, texture, width, height)
        local button = g.MenuTemplates.AttachAutoHideButton(parent, texture)
        button:SetSize(width or 16, height or 16)
        return button
    end
    for _, name in ipairs({ "Gear", "Cancel" }) do
        defs["MenuTemplates.AttachAutoHide" .. name .. "Button"] = function(parent)
            return g.MenuTemplates.AttachUtilityButton(parent, g.MenuVariants[name .. "ButtonTexture"])
        end
    end
    defs["MenuTemplates.SetUtilityButtonClickHandler"] = function(button, fn)
        button:SetScript("OnClick", function(_, which) if which == "LeftButton" then fn() end end)
    end
    defs["MenuTemplates.SetUtilityButtonTooltipText"] = function(button, text)
        g.MenuUtil.HookTooltipScripts(button, function(tip) g.GameTooltip_SetTitle(tip, text) end)
    end
    defs["MenuTemplates.SetUtilityButtonLockedEnabledState"] = function(button, locked) button.lockedEnabledState = locked end
    defs["MenuTemplates.SetUtilityButtonAnchor"] = function(button, anchor, relative, dx, dy)
        local p, _, q, x, y = anchor:Get()
        button:SetPoint(p, relative, q, x + (not era and dx or 0), y + (not era and dy or 0))
    end
    defs["MenuTemplates.AttachNewFeatureFrame"] = function(parent)
        local frame = parent:AttachTemplate("NewFeatureLabelTemplate")
        frame.noRecurseHierarchy = true
        return frame
    end
    defs["MenuTemplates.AttachTexture"] = function(parent, asset, point, x, y)
        local t = parent:AttachTexture()
        t:SetPoint(point or "RIGHT", x or 0, y or 0)
        if g.C_Texture.GetAtlasInfo(asset) then t:SetAtlas(asset, false) else t:SetTexture(asset) end
        return t
    end
    defs["MenuTemplates.RecurseSetupFontString"] = function(frame)
        for _, font in ipairs({ frame:GetRegions() }) do
            if font:IsObjectType("FontString") and not font.autoEnableTextColors then
                local colors = { [true] = g.CreateColor(font:GetTextColor()), [false] = g.DISABLED_FONT_COLOR }
                font.autoEnableTextColors = colors
                local set = font.SetTextColor
                function font:SetTextColor(r, green, b, alpha)
                    local dr, dg, db, da = colors[false]:GetRGBA()
                    if r ~= dr or green ~= dg or b ~= db or (alpha or 1) ~= da then
                        colors[true] = g.CreateColor(r, green, b, alpha)
                    end
                    set(self, r, green, b, alpha)
                end
            end
        end
        for _, child in ipairs({ frame:GetChildren() }) do g.MenuTemplates.RecurseSetupFontString(child) end
    end
    defs["MenuTemplates.SetHierarchyEnabled"] = function(frame, enabled)
        if frame.noRecurseHierarchy then return end
        if frame.lockedEnabledState ~= nil then enabled = frame.lockedEnabledState end
        for _, region in ipairs({ frame:GetRegions() }) do
            if not region.noRecurseHierarchy then
                if region.autoEnableTextColors then region:SetTextColor(region.autoEnableTextColors[enabled]:GetRGBA())
                elseif region:IsObjectType("Texture") then region:SetDesaturation(enabled and 0 or 1) end
            end
        end
        for _, child in ipairs({ frame:GetChildren() }) do g.MenuTemplates.SetHierarchyEnabled(child, enabled) end
    end
end

-- Blizzard_Menu/Menu.lua, MenuUtil.lua and MenuTemplates.lua. Context menus use
-- the same descriptions as the packaged dropdown, including with local UI source.
local function menuActions(defs, Desc, newDesc, inserters, era, st)
    local g, manager, active = _G, {}
    local owners = setmetatable({}, { __mode = "k" })
    -- Blizzard_Menu/Menu.lua shares callbacks across the description tree.
    local insert = Desc.Insert
    function Desc:Insert(child)
        local root = self.root or self
        child.root = root
        insert(self, child)
        for _, fn in ipairs(root.changedCallbacks or {}) do fn() end
        return child
    end
    function Desc:AddMenuChangedCallback(fn)
        self.changedCallbacks = self.changedCallbacks or {}
        table.insert(self.changedCallbacks, fn)
    end
    function Desc:AddMenuResponseCallback(fn)
        self.responseCallbacks = self.responseCallbacks or {}
        table.insert(self.responseCallbacks, fn)
    end
    -- Menu.lua runs the row's own handler first, then the one of the description, with the row and the description.
    for _, script in ipairs({ "OnEnter", "OnLeave" }) do
        local key = "hover" .. script
        Desc["Set" .. script] = function(self, fn) self[key] = fn end
        Desc["Get" .. script] = function(self) return self[key] end
        Desc["Hook" .. script] = function(self, fn)
            local before = self[key]
            self[key] = before and function(...) before(...); fn(...) end or fn
        end
        Desc["Handle" .. script] = function(self, frame)
            local own = rawget(frame, script)
            if own then own(frame, self) end
            if self[key] then self[key](frame, self) end
            if script == "OnLeave" then
                local tip = self:GetTooltipFrame()
                if tip:GetOwner() == frame then
                    tip:Hide()
                    tip:SetWindow(nil)
                end
            end
        end
    end
    function Desc:SetTooltipFrame(tip) (self.root or self).tooltipFrame = tip end
    function Desc:GetTooltipFrame() return (self.root or self).tooltipFrame or g.GetAppropriateTooltip() end
    function Desc:SetSelectionIgnored() self.isSelectionIgnored = true end
    function Desc:IsSelectionIgnored() return self.isSelectionIgnored == true end
    function Desc:SetMinimumWidth(width) self.minimumWidth = width end
    function Desc:GetMinimumWidth() return self.minimumWidth or 0 end
    function Desc:SetTag(tag, data) self.tag, self.contextData = tag, data end
    function Desc:GetTag() return self.tag end
    function Desc:SetData(data) self.data = data end
    function Desc:GetData() return self.data end
    function Desc:SetEnabled(value) self.isEnabled = value end
    function Desc:IsEnabled()
        if type(self.isEnabled) == "function" then return self.isEnabled(self) end
        return self.isEnabled ~= false
    end
    function Desc:SetCanSelect(value) self.canSelect = value end
    function Desc:CanSelect()
        if not self:IsEnabled() then return false end
        if type(self.canSelect) == "function" then return self.canSelect(self.data) end
        return self.canSelect ~= false
    end
    function Desc:SetIsSelected(fn) self.isSelected = fn end
    function Desc:IsRadio() return self.kind == "radio" end
    function Desc:IsCheckbox() return self.kind == "checkbox" end
    function Desc:HasElements() return #self.elements > 0 end
    function Desc:SetResponder(fn) self.responder, self.callback, self.setSelected = fn, nil, nil end
    function Desc:HasResponder() return (self.responder or self.callback or self.setSelected) ~= nil end
    function Desc:SetResponse(value) self.defaultResponse = value end
    function Desc:GetDefaultResponse(context, button)
        if type(self.defaultResponse) == "function" then return self.defaultResponse(context, button) end
        return self.defaultResponse
    end
    function Desc:Pick(context, button)
        assert(context, "MenuElementDescriptionProxyMixin:Pick() called without an input context.")
        if not self:CanSelect() or not self:HasResponder() then return false end
        local respond = self.responder or self.callback or self.setSelected
        local response = self:GetDefaultResponse(context, button)
        local menu = self.menu
        response = respond(self.data, { context = context, buttonName = button }, menu) or response
        if menu then menu:SendResponse(self, response) end
        return true, response
    end
    local function attach(frame)
        function frame:AttachTexture() return self:CreateTexture(nil, "ARTWORK") end
        function frame:AttachFontString()
            local font = self:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            font.SetTextToFit = font.SetText
            return font
        end
        function frame:AttachFrame(kind) return g.CreateFrame(kind, nil, self) end
        function frame:AttachTemplate(template)
            local button = template == "WowMenuAutoHideButtonTemplate" or template == "ColorSwatchTemplate"
            local child = g.CreateFrame(button and "Button" or "Frame", nil, self, template)
            if template == "WowMenuAutoHideButtonTemplate" and not child.Texture then
                child.Texture = child:CreateTexture(nil, "ARTWORK")
            end
            return child
        end
    end
    local function initialize(menu, desc, row)
        desc.menu, row.description = menu, desc
        if desc.kind == "divider" then row.divider = g.MenuVariants.CreateDivider(row)
        elseif desc.kind == "spacer" then row:SetHeight(desc.extent or 10)
        elseif desc.kind == "checkbox" or desc.kind == "radio" then
            local make = desc.kind == "checkbox" and g.MenuVariants.CreateCheckbox or g.MenuVariants.CreateRadio
            make(desc.text, row, desc.isSelected, desc.data)
        elseif desc.kind == "search" then g.MenuVariants.CreateSearchEntry(desc.text, row, desc.data)
        elseif desc.text then
            row.fontString = g.MenuVariants.CreateFontString(row)
            row.fontString:SetText(desc.text)
            if desc.kind == "red" then row.fontString:SetTextColor(g.RED_FONT_COLOR:GetRGB()) end
            if desc.colorInfo then
                row.colorSwatch = row:AttachTemplate("ColorSwatchTemplate")
                row.colorSwatch:SetSize(16, 16)
                call(row.colorSwatch, "SetColorRGB", desc.colorInfo.r, desc.colorInfo.g, desc.colorInfo.b)
            end
        end
        if desc:HasResponder() then
            row:SetScript("OnClick", function(_, button) desc:Pick(g.MenuInputContext.MouseButton, button) end)
        end
        local width, height
        for _, fn in ipairs(desc.initializers) do
            local w, h = fn(row, desc, menu)
            if w and h then width, height = w, h end
        end
        if width then row:SetSize(width, height) end
        -- After the initializers, so none of them can replace these two.
        for _, script in ipairs({ "OnEnter", "OnLeave" }) do
            row:SetScript(script, function() desc["Handle" .. script](desc, row) end)
        end
    end
    -- Closing a menu hides its entries, so the entry under the mouse gets its OnLeave.
    local function leaveRow(menu)
        local row = st and st.hovered
        local parent = row
        while parent and parent ~= menu do parent = parent:GetParent() end
        if not parent then return end
        st.hovered = nil
        local fn = row:GetScript("OnLeave")
        if fn then fn(row) end
        for _, hook in ipairs((rawget(row, "hooks") or {}).OnLeave or {}) do hook(row) end
    end
    if st then st.menuRows = { attach = attach, initialize = initialize, description = Desc } end
    function manager:GetOpenMenu() return active end
    function manager:IsAnyMenuOpen() return active ~= nil end
    function manager:CloseMenu(menu)
        if active and active == menu then
            active = nil
            local dropdown = menu.owner and menu.owner.menu == menu and menu.owner
            if dropdown then dropdown.menu = nil end
            for _, desc in ipairs(menu.description.elements) do desc.menu = nil end
            menu:Hide()
            if menu.closedCallback then menu.closedCallback(menu, nil)
            elseif dropdown and type(dropdown.OnMenuClosed)=="function" then dropdown:OnMenuClosed(menu,nil) end
            leaveRow(menu)
        end
    end
    function manager:CloseMenus() self:CloseMenu(active) end
    function manager:HandleESC()
        if not active then return false end
        self:CloseMenus()
        return true
    end
    function manager:OpenMenu(owner, root, anchor)
        self:CloseMenus()
        local menu = g.CreateFrame("Frame", nil, owner)
        active = menu
        menu.owner, menu.description, menu.isMenuProxy = owner, root, true
        if owner and owner.HookScript and not owners[owner] then
            owners[owner] = true
            owner:HookScript("OnHide", function(frame)
                if active and active.owner == frame then manager:CloseMenus() end
            end)
        end
        if anchor then anchor:SetPoint(menu, true) end
        function menu:GetOwnerRegion() return self.owner end
        function menu:SetClosedCallback(fn) self.closedCallback = fn end
        function menu:Close() manager:CloseMenu(self) end
        function menu:EnumerateElementDescriptions(fn)
            for i, child in self.description:EnumerateElementDescriptions() do fn(i, child) end
        end
        function menu:SendResponse(desc, response)
            -- DropdownButton.lua registers one callback on the assigned root.
            -- Context menus can share the owner without using that root.
            if self.description.responseCallbacks then
                for _, fn in ipairs(self.description.responseCallbacks) do fn(self, desc) end
            elseif type(owner) == "table" and rawget(owner,"menuDescription") == self.description
                and type(rawget(owner,"OnMenuResponse")) == "function" then
                owner:OnMenuResponse(self, desc)
            end
            if response == g.MenuResponse.Refresh and desc.menu == self then
                for _, row in ipairs(self.rows) do
                    local d = row.description
                    for _, region in ipairs({ row:GetRegions() }) do region:Hide() end
                    for _, child in ipairs({ row:GetChildren() }) do child:Hide() end
                    row.OnEnter, row.OnLeave = nil, nil
                    initialize(self, d, row)
                end
            elseif response == g.MenuResponse.Close or ((not response or response == g.MenuResponse.CloseAll) and not desc:HasElements()) then
                self:Close()
            end
        end
        menu:SetScript("OnHide", function(self) self:Close() end)
        function menu:SetMenuDescription(description)
            for _, row in ipairs(self.rows or {}) do
                row.description.menu = nil
                row:Hide()
            end
            self.rows, self.description = {}, description
            for i, child in description:EnumerateElementDescriptions() do
                local row = g.CreateFrame(child:HasResponder() and "Button" or "Frame", nil, self, child.template)
                self.rows[i] = row
                attach(row)
                initialize(self, child, row)
            end
        end
        menu:SetMenuDescription(root)
        return menu
    end
    function manager:OpenContextMenu(owner, root) return self:OpenMenu(owner, root) end
    defs["Menu.GetManager"] = function() return manager end
    defs["Menu.GetOpenMenuTags"] = function() return { active and active.description.tag } end
    defs["Menu.PrintOpenMenuTags"] = function() g.print(table.concat(g.Menu.GetOpenMenuTags(), g.LIST_DELIMITER)) end
    defs["Menu.IsMenuProxy"] = function(frame) return frame.isMenuProxy == true end
    if not era then
        for key, kind in pairs({ CreateHighlightButton = "highlight", CreateRedHighlightButton = "red", CreateSearchEntry = "search" }) do
            inserters[key] = function(text, callback, data, onEnter)
                return newDesc(kind, text, { callback = callback, data = data, onEnter = onEnter })
            end
        end
    end
    for key, make in pairs(inserters) do defs["MenuTemplates." .. key] = make end
    local function variadic(owner, context, make, ...)
        local rows = { ... }
        local function populate(_, root)
            for _, row in ipairs(rows) do root:Insert(make(unpack(row))) end
        end
        if context then return g.MenuUtil.CreateContextMenu(owner, populate) end
        owner:SetupMenu(populate)
    end
    for _, context in ipairs({ true, false }) do
        local suffix = context and "ContextMenu" or "Menu"
        defs["MenuUtil.CreateButton" .. suffix] = function(owner, ...)
            return variadic(owner, context, g.MenuUtil.CreateButton, ...)
        end
        for _, key in ipairs({ "CreateRadio", "CreateCheckbox" }) do
            defs["MenuUtil." .. key .. suffix] = function(owner, selected, set, ...)
                return variadic(owner, context, function(text, data) return g.MenuUtil[key](text, selected, set, data) end, ...)
            end
        end
        defs["MenuUtil.CreateEnumRadio" .. suffix] = function(owner, enum, translate, selected, set, order)
            local rows = {}
            for _, value in pairs(enum) do rows[#rows + 1] = { translate(value), value } end
            table.sort(rows, function(a, b)
                if order then return order[a[2]] < order[b[2]] end
                return a[2] < b[2]
            end)
            return g.MenuUtil["CreateRadio" .. suffix](owner, selected, set, unpack(rows))
        end
    end
end

-- Blizzard_SharedXMLBase/FrameUtil.lua
local function frameUtilities(defs, env, era)
    local g, u = _G, {}
    function u.RegisterUpdateFunction(frame, frequency, callback)
        local remaining = frequency
        frame.canUpdate = true
        frame:SetScript("OnUpdate", function(self, dt)
            if not self.canUpdate then return end
            remaining = remaining - dt
            if remaining <= 0 then
                remaining = frequency
                callback(frame, dt)
            end
        end)
    end
    function u.UnregisterUpdateFunction(frame)
        frame.canUpdate = false
        frame:SetScript("OnUpdate", nil)
    end
    function u.RegisterFrameForEvents(frame, events)
        for _, event in ipairs(events) do frame:RegisterEvent(event) end
    end
    function u.UnregisterFrameForEvents(frame, events)
        for _, event in ipairs(events) do frame:UnregisterEvent(event) end
    end
    function u.RegisterFrameForUnitEvents(frame, events, ...)
        for _, event in ipairs(events) do frame:RegisterUnitEvent(event, ...) end
    end
    function u.RegisterFrameForEventCallbacks(frame, events)
        for event, fn in pairs(events) do frame:RegisterEventCallback(event, fn) end
    end
    function u.RegisterFrameForEventCallbackFields(frame, events)
        for event, key in pairs(events) do frame:RegisterEventCallback(event, frame[key]) end
    end
    function u.UnregisterFrameForEventCallbacks(frame, events)
        for event in pairs(events) do frame:UnregisterEventCallback(event) end
    end
    function defs.DoesAncestryInclude(ancestor, frame)
        while ancestor and frame do
            if frame == ancestor then return true end
            frame = frame:GetParent()
        end
        return false
    end
    function defs.DoesAncestryIncludeAny(ancestor, frames)
        for _, f in ipairs(frames) do if g.DoesAncestryInclude(ancestor, f) then return true end end
        return false
    end
    function u.DialogStyleGlobalMouseDown(frame, button, ...)
        local focus = g.GetMouseFoci()
        if g.DoesAncestryIncludeAny(frame, focus) then return end
        for i = 1, select("#", ...) do if g.DoesAncestryIncludeAny(select(i, ...), focus) then return end end
        frame:Hide()
    end
    local scripts = { "OnLoad", "OnShow", "OnHide", "OnEvent", "OnEnter", "OnLeave", "OnClick", "OnDragStart", "OnReceiveDrag" }
    function u.ReflectStandardScriptHandlers(frame)
        for _, script in ipairs(scripts) do
            if frame[script] ~= nil then frame:SetScript(script, frame[script]) end
        end
        if frame.OnLoad then frame:OnLoad() end
        if frame.OnShow and frame:IsVisible() then frame:OnShow() end
    end
    function u.SpecializeFrameWithMixins(frame, ...)
        g.Mixin(frame, ...)
        g.FrameUtil.ReflectStandardScriptHandlers(frame)
    end
    function u.RegisterForVariablesLoaded(frame, load)
        if frame.savedVariablesEventRegistered then error("Cannot re-register for variables loaded.") end
        frame.savedVariablesEventRegistered = true
        g.EventUtil.ContinueOnVariablesLoaded(function() load(frame) end)
    end
    function u.GetRootParent(frame)
        local parent = frame:GetParent()
        while parent and parent:GetParent() do parent = parent:GetParent() end
        return parent
    end
    function u.CreateFrame(name, parent, template)
        local info = g.C_XMLUtil.GetTemplateInfo(template)
        return g.CreateFrame(info and info.type or "Frame", name, parent, template)
    end
    function u.UpdateScaleForFit(frame, extraWidth, extraHeight)
        g.FrameUtil.UpdateScaleForFitSpecific(frame, frame:GetWidth() + (extraWidth or 0), frame:GetHeight() + (extraHeight or 0))
    end
    function u.UpdateScaleForFitSpecific(frame, width, height)
        frame:SetScale(1)
        local parent = g.GetAppropriateTopLevelParent()
        local x, y = parent:GetWidth() / (width or frame:GetWidth()), parent:GetHeight() / (height or frame:GetHeight())
        if x < 1 or y < 1 then frame:SetScale(math.min(x, y)) end
    end
    if not era then
        function u.GetScreenQuadrant(frame)
            local x, y = frame:GetCenter()
            local scale = frame:GetScale()
            return (y * scale < g.UIParent:GetHeight()/2 and 0 or 2) + (x * scale < g.UIParent:GetWidth()/2 and 1 or 2)
        end
    end
    function u.SetParentMaintainRenderLayering(frame, parent)
        local strata, level, window = frame:GetFrameStrata(), frame:GetFrameLevel(), frame:GetWindow()
        frame:SetParent(parent)
        frame:SetWindow(window)
        frame:SetFrameStrata(strata)
        frame:SetFrameLevel(level)
    end
    function u.RegisterForTopLevelParentChanged(frame)
        g.EventRegistry:RegisterCallback("UI.AlternateTopLevelParentChanged", function() g.FrameUtil.UpdateTopLevelParent(frame) end, frame)
    end
    function u.UpdateTopLevelParent(frame)
        local parent = g.GetAppropriateTopLevelParent()
        if parent and parent ~= frame:GetParent() then g.FrameUtil.SetParentMaintainRenderLayering(frame, parent) end
    end
    function u.InitFrameAnimTransition(frame, config)
        g.Mixin(frame, g.AnimTransitionMixin)
        frame:InitAnimTransition(config)
    end
    defs["AnimTransitionMixin.InitAnimTransition"] = function(frame, config)
        frame.animTransitionConfig = g.Mixin({duration = .3, hideOnAnimOut = false}, config or {})
    end
    defs["AnimTransitionMixin.GetTranslationDeltas"] = function(frame, direction, out)
        local t, c = g.AnimTransitionMixinTransitionType, frame.animTransitionConfig
        if direction == t.SlideLeft or direction == t.SlideRight then
            local dx = c.distanceX or frame:GetWidth()
            if direction == t.SlideLeft then dx = -dx end
            return out and dx or -dx, 0
        elseif direction == t.SlideTop or direction == t.SlideBottom then
            local dy = c.distanceY or frame:GetHeight()
            if direction == t.SlideBottom then dy = -dy end
            return 0, out and dy or -dy
        end
        return 0, 0
    end
    local after = env.after9
    env.after9 = function()
        after()
        if not era and not g.FrameUtilQuadrantEnum then g.FrameUtilQuadrantEnum = { BottomLeft=1, BottomRight=2, TopLeft=3, TopRight=4 } end
        g.AnimTransitionMixinTransitionType = g.AnimTransitionMixinTransitionType or { SlideLeft=1, SlideRight=2, SlideTop=3, SlideBottom=4 }
    end
    for key, fn in pairs(u) do defs["FrameUtil." .. key] = fn end
end

-- SharedXML/HelpTip.lua, Blizzard_HelpPlate and SharedXMLGame/Tooltip/TooltipUtil.lua.
local function helpWidgets(defs, env, era, pool)
    local g, h, p, u = _G, {}, {}, {}
    local function blocked()
        return g.Kiosk.IsEnabled() or (not era and g.InputUtil.IsGamepadUIEnabled())
    end
    function h:SetHelpTipsEnabled(flag, enabled) self.supressHelpTips[flag] = enabled or false end
    function h:AreHelpTipsEnabled()
        if blocked() or g.GetCVarBool("hideHelptips") then return false end
        for _, enabled in pairs(self.supressHelpTips) do if not enabled then return false end end
        return true
    end
    function h:IsRestricted(info)
        if not (g.C_PlayerInfo and g.C_PlayerInfo.IsPlayerInRPE()) then return false end
        return info.system ~= "TutorialSoftTargetInteraction" and info.system ~= "EditMode"
            and info.text ~= g.TALENT_MICRO_BUTTON_NO_HERO_SPEC and info.text ~= g.TALENT_MICRO_BUTTON_UNSPENT_TALENTS
            and info.text ~= g.NPEV2_TALENTS_STARTER_BUILD and info.text ~= g.TUTORIAL_SUPERTRACK_STEP_1
    end
    function h:IsPointVertical(point) return point <= self.Point.BottomEdgeRight end
    function h:CanShow(info)
        if not self:AreHelpTipsEnabled() or self:IsRestricted(info) then return false end
        if info.checkCVars then
            if info.cvar and g.GetCVar(info.cvar) == info.cvarValue then return false end
            if info.cvarBitfield and g.GetCVarBitfield(info.cvarBitfield, info.bitfieldFlag) then return false end
        end
        if info.system and info.systemPriority then
            for f in self.framePool:EnumerateActive() do
                if f:MatchesSystem(info.system) and f.info.systemPriority then
                    if info.systemPriority <= f.info.systemPriority then return false end
                    f:Close()
                    break
                end
            end
        end
        return true
    end
    function h:Show(parent, info, region)
        assert(info and info.text, "Invalid helptip info")
        assert((info.bitfieldFlag == nil) == (info.cvarBitfield == nil))
        if not self:CanShow(info) then return false end
        if not self:IsShowing(parent, info.text) then
            local f = self.framePool:Acquire()
            f.width = self.width + (info.extraRightMarginPadding or 0)
            f:SetWidth(f.width)
            f:Init(parent, info, region or parent)
            f:Show()
        end
        return true
    end
    local function matching(method, action, all)
        return function(self, key, text)
            local found = {}
            for f in self.framePool:EnumerateActive() do
                if f[method](f, key, text) then
                    if not action then return true end
                    found[#found + 1] = f
                    if not all then break end
                end
            end
            if not action then return false end
            for _, f in ipairs(found) do f[action](f) end
        end
    end
    h.IsShowing = matching("Matches")
    function h:IsShowingAny(parent) return self:IsShowing(parent) end
    h.IsShowingAnyInSystem = matching("MatchesSystem")
    h.Hide = matching("Matches", "Close")
    h.HideAll = matching("Matches", "Close", true)
    h.HideAllSystem = matching("MatchesSystem", "Close", true)
    h.Acknowledge = matching("Matches", "Acknowledge")
    h.AcknowledgeSystem = matching("MatchesSystem", "Acknowledge", true)
    function h:Release(f) self.framePool:Release(f, not era) end
    function h:ForceHideAll()
        self:SetHelpTipsEnabled("ForceHideAll", false)
        self.framePool:ReleaseAll()
        self:SetHelpTipsEnabled("ForceHideAll", true)
    end

    -- HelpTipTemplate supplies the methods and children. A ReleaseAll reset
    -- can hide a visible frame synchronously. Avoid a second pool release.
    local function reset(_, f)
        local onHide=f:GetScript("OnHide")
        if f:IsShown() then
            f:SetScript("OnHide",nil)
            f:UnregisterEvent("UI_SCALE_CHANGED")
            f:UnregisterEvent("DISPLAY_SIZE_CHANGED")
            -- Era normally detaches these in OnHide. ReleaseAll bypasses
            -- that script to keep a synchronous release from recursing.
            if era then
                if f.relativeRegion then g.FrameWatcher:StopWatchingFrame(f.relativeRegion) end
                local append=f.info and f.info.appendFrame
                if append then append:Hide(); append:ClearAllPoints(); append:SetParent(g.UIParent) end
                f:SetHideReason(nil)
            end
        end
        if not era then f:Reset(); f:SetParent(nil) end
        f:ClearAllPoints()
        f:Hide()
        if era then f:Reset() end
        f:SetScript("OnHide",onHide)
    end

    local current, tutorial, canvas, tooltip, tiles
    function p.GetEffectiveScale()
        canvas:SetParent(g.GetAppropriateTopLevelParent() or g.UIParent)
        return canvas:GetEffectiveScale()
    end
    function p.HideTooltip() tooltip:Hide() end
    function p.IsShowingHelpInfo(info) return current == info end
    function p.IsShowingTutorialTooltip(info) return tooltip.tutorialHelpInfo == info and tooltip:IsVisible() end
    function p.ShowTutorialTooltip(info, button)
        if blocked() then return end
        tutorial = true
        tooltip:InitFromMainHelpPlateButton(button)
        tooltip.tutorialHelpInfo = info
    end
    function p.Hide()
        if not current then return end
        current, tutorial = nil, false
        tiles:ReleaseAll()
        canvas:Hide()
        tooltip:Hide()
    end
    function p.Show(info, parent, button)
        p.Hide()
        current = info
        local viewed = {}
        for _, entry in ipairs(info) do
            local tile, box, pos = tiles:Acquire(), entry.HighLightBox, entry.ButtonPos
            tile.Button = tile.Button or g.CreateFrame("Button", nil, tile)
            tile:SetSize(box.width, box.height)
            tile:SetPoint("TOPLEFT", canvas, "TOPLEFT", box.x, box.y)
            tile.Button:ClearAllPoints()
            tile.Button:SetPoint("TOPLEFT", canvas, "TOPLEFT", pos.x, pos.y)
            tile:SetScript("OnEnter", function()
                tooltip:Init(tile.Button, entry.ToolTipText, entry.ToolTipDir or "RIGHT")
            end)
            tile:SetScript("OnLeave", function()
                tooltip:Hide()
                viewed[tile] = true
                if tutorial then
                    for other in tiles:EnumerateActive() do if not viewed[other] then return end end
                    button:ShowTooltip()
                end
            end)
            tile:Show()
        end
        p.GetEffectiveScale()
        canvas:SetFrameStrata("DIALOG")
        canvas:ClearAllPoints()
        canvas:SetPoint("TOPLEFT", parent, "TOPLEFT", info.FramePos.x, info.FramePos.y)
        canvas:SetSize(info.FrameSize.width, info.FrameSize.height)
        canvas:Show()
    end

    local after = env.after9
    env.after9 = function()
        after()
        local tip = g.HelpTip
        tip.width, tip.supressHelpTips = 226, tip.supressHelpTips or {}
        tip.Point = { TopEdgeLeft=1, TopEdgeCenter=2, TopEdgeRight=3, BottomEdgeLeft=4, BottomEdgeCenter=5,
            BottomEdgeRight=6, RightEdgeTop=7, RightEdgeCenter=8, RightEdgeBottom=9, LeftEdgeTop=10, LeftEdgeCenter=11, LeftEdgeBottom=12 }
        tip.Alignment = { Left=1, Center=2, Right=3, Top=1, Bottom=3 }
        tip.ButtonStyle = { None=1, Close=2, Okay=3, GotIt=4, Next=5, Exit=6 }
        tip.HideReason = { Closed=1, Acknowledged=2, TargetHidden=3 }
        local private = tip.framePool and tip.framePool.private
        tip.framePool = pool("Frame", nil, "HelpTipTemplate", reset)
        tip.framePool.private = private
        canvas, tooltip = g.HelpPlateCanvas, g.HelpPlateTooltip
        tiles = pool("Frame", canvas, "HelpPlateTile")
        canvas:Hide()
        tooltip:Hide()
        tooltip.Text = tooltip.Text or tooltip:CreateFontString(nil, "ARTWORK", "GameFontHighlightLeft")
        tooltip:SetScript("OnHide", function(frame) frame.tutorialHelpInfo = nil end)
        function tooltip:Init(button, text, dir)
            self:SetParent(g.GetAppropriateTopLevelParent() or g.UIParent)
            self:SetFrameStrata("FULLSCREEN_DIALOG")
            self:ClearAllPoints()
            local anchor = ({UP="BOTTOM",DOWN="TOP",LEFT="RIGHT",RIGHT="LEFT"})[dir]
            if anchor then
                self:SetPoint(anchor, button, dir == "UP" and "TOP" or dir == "DOWN" and "BOTTOM" or dir,
                    dir == "LEFT" and -10 or dir == "RIGHT" and 10 or 0, dir == "DOWN" and -10 or dir == "UP" and 10 or 0)
            end
            self.Text:SetText(text)
            self:SetHeight(self.Text:GetHeight() + 30)
            self:Show()
        end
        function tooltip:InitFromMainHelpPlateButton(button)
            self:Init(button, button.mainHelpPlateButtonTooltipText or g.MAIN_HELP_BUTTON_TOOLTIP, "RIGHT")
        end
        if not era then
            for _, name in ipairs({"GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
                "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2"}) do
                g[name].IsTooltipType = g.TooltipDataHandlerMixin.IsTooltipType
            end
        end
    end
    for key, fn in pairs(h) do defs["HelpTip." .. key] = fn end
    for key, fn in pairs(p) do defs["HelpPlate." .. key] = fn end
    if era then return end
    defs["TooltipDataHandlerMixin.IsTooltipType"] = function(t, kind)
        local data = t:GetPrimaryTooltipData()
        return data and data.type == kind
    end
    function u.ShouldDoItemComparison(t)
        return (not t.suppressAutomaticCompareItem and g.GetCVarBool("alwaysCompareItems")) or g.IsModifiedClick("COMPAREITEMS")
    end
    function u.GetDisplayedItem(t)
        if not t:IsTooltipType(g.Enum.TooltipDataType.Item) then return end
        local d = t:GetPrimaryTooltipData()
        local link = d.hyperlink
        if d.guid then link = g.C_Item.GetItemLinkByGUID(d.guid) end
        if link then return g.C_Item.GetItemInfo(link), link, d.id end
    end
    function u.GetDisplayedSpell(t)
        if not t:IsTooltipType(g.Enum.TooltipDataType.Spell) then return end
        local id = t:GetPrimaryTooltipData().id
        return g.C_Spell.GetSpellName(id), id
    end
    function u.GetDisplayedUnit(t)
        if not t:IsTooltipType(g.Enum.TooltipDataType.Unit) then return end
        local guid = t:GetPrimaryTooltipData().guid
        local unit = guid and g.UnitTokenFromGUID(guid)
        return unit and g.UnitName(unit), unit, guid
    end
    function u.FindLinesFromData(types, data)
        local wanted, rows = {}, {}
        if types and data then
            for _, kind in pairs(types) do wanted[kind] = true end
            for _, row in ipairs(data.lines) do if wanted[row.type] then rows[#rows + 1] = row end end
        end
        return rows
    end
    function u.FindLinesFromGetter(types, getter, ...)
        return u.FindLinesFromData(types, g.C_TooltipInfo[getter](...))
    end
    function u.DebugCopyGameTooltip()
        local output = ""
        for i = 1, g.GameTooltip:NumLines() do
            local right = g["GameTooltipTextRight" .. i]:GetText()
            output = output .. "\n" .. g["GameTooltipTextLeft" .. i]:GetText()
            if right and right ~= "" then output = output .. "\t\t" .. right end
        end
        if output ~= "" then
            g.CopyToClipboard(output)
            g.ChatFrameUtil.DisplaySystemMessageInPrimary("GameTooltip copied to clipboard")
        end
    end
    for key, fn in pairs(u) do defs["TooltipUtil." .. key] = fn end
end

-- Anchor and setting values from Blizzard_EditMode/{Classic,Mainline}/EditModePresetLayouts.lua.
-- Rows contain system, index, point, relativeTo, relativePoint, offsets, settings,
-- bottomBarOffsetX and bottomBarExcludeFromStackIncrement. Classic/gamepad store changes from modern.
local function presetMaps(era)
    local modern, classic, gamepad
    local function apply(map, rows)
        for _, r in ipairs(rows) do
            local target, key = map, r[1]
            if r[2] then
                map[key] = map[key] or {}
                target, key = map[key], r[2]
            end
            target[key] = { settings = r[8], anchorInfo = { point = r[3], relativeTo = r[4], relativePoint = r[5],
                offsetX = r[6], offsetY = r[7], bottomBarOffsetX = r[9], bottomBarExcludeFromStackIncrement = r[10] } }
        end
        return map
    end
    if era then
        modern = apply({}, {
            {0, 1, "BOTTOMLEFT", "MainMenuBarArtFrame", "BOTTOMLEFT", 8, 4, {[0]=0,[1]=1,[2]=12,[3]=5,[4]=6,[6]=0,[8]=0,[9]=0}},
            {0, 2, "BOTTOMRIGHT", "UIParent", "BOTTOM", -6, 52, {[0]=0,[1]=1,[2]=12,[3]=5,[4]=6,[5]=0,[9]=0}},
            {0, 3, "BOTTOMLEFT", "UIParent", "BOTTOM", 6, 52, {[0]=0,[1]=1,[2]=12,[3]=5,[4]=6,[5]=0,[9]=0}},
            {0, 4, "RIGHT", "UIParent", "RIGHT", -2, -35, {[0]=1,[1]=1,[2]=12,[3]=5,[4]=6,[5]=0,[9]=0}},
            {0, 5, "RIGHT", "UIParent", "RIGHT", -2, -35, {[0]=1,[1]=1,[2]=12,[3]=5,[4]=6,[5]=0,[9]=0}},
            {0, 6, "TOP", "UIParent", "CENTER", 0, 0, {[0]=0,[1]=1,[2]=12,[3]=5,[4]=6,[5]=0,[9]=0}},
            {0, 7, "TOP", "UIParent", "CENTER", 0, -50, {[0]=0,[1]=1,[2]=12,[3]=5,[4]=6,[5]=0,[9]=0}},
            {0, 8, "TOP", "UIParent", "CENTER", 0, -100, {[0]=0,[1]=1,[2]=12,[3]=5,[4]=6,[5]=0,[9]=0}},
            {0, 11, "BOTTOMLEFT", "UIParent", "BOTTOM", -470.5, 51, {[0]=0,[1]=1,[3]=5,[4]=7}},
            {0, 12, "BOTTOMLEFT", "UIParent", "BOTTOM", -441, 50, {[0]=0,[1]=1,[3]=5,[4]=8,[9]=0}},
            {0, 13, "BOTTOMLEFT", "UIParent", "BOTTOM", -470.5, 51, {[0]=0,[1]=1,[3]=5,[4]=7}},
            {1, nil, "CENTER", "UIParent", "CENTER", 0, 0, {[0]=0,[1]=0}},
            {2, nil, "TOPRIGHT", "UIParent", "TOPRIGHT", 0, 0, {[0]=0,[1]=0,[2]=5}},
            {3, 1, "BOTTOMRIGHT", "UIParent", "BOTTOM", -300, 250, {[16]=0}},
            {3, 2, "BOTTOMLEFT", "UIParent", "BOTTOM", 300, 250, {[16]=0,[2]=0}},
            {3, 3, "BOTTOMLEFT", "UIParent", "BOTTOM", 520, 265, {[16]=0,[2]=0,[3]=0}},
            {3, 4, "TOPLEFT", "CompactRaidFrameManager", "TOPRIGHT", 0, 12, {[10]=26,[11]=8,[12]=0,[14]=1,[16]=0,[18]=0,[19]=5,[20]=100,[4]=0,[5]=0,[6]=0}},
            {3, 5, "TOPLEFT", "CompactRaidFrameManager", "TOPRIGHT", 0, -5, {[10]=26,[11]=8,[12]=0,[13]=0,[14]=0,[15]=5,[18]=0,[19]=5,[20]=100,[9]=0}},
            {3, 8, "CENTER", "UIParent", "CENTER", 0, 0, {[16]=0}},
            {5, nil, "BOTTOM", "UIParent", "BOTTOM", 0, 0, {}},
            {6, 1, "TOPRIGHT", "UIParent", "TOPRIGHT", -187, -13, {[0]=0,[1]=0,[2]=0,[3]=11,[5]=5,[6]=5}},
            {6, 2, "TOPRIGHT", "UIParent", "TOPRIGHT", -202, -152, {[0]=0,[1]=0,[2]=0,[4]=8,[5]=5,[6]=5}},
            {8, nil, "BOTTOMLEFT", "UIParent", "BOTTOMLEFT", 35, 110, {[0]=4,[1]=30,[2]=1,[3]=20}},
            {9, nil, "BOTTOMLEFT", "UIParent", "BOTTOM", -470.5, 51, {}},
            {13, nil, "BOTTOMLEFT", "MainMenuBarArtFrame", "BOTTOM", 40, 2, {[0]=0,[1]=0,[2]=6}},
            {14, nil, "BOTTOMRIGHT", "MainMenuBarArtFrame", "BOTTOMRIGHT", -6, 2, {[0]=0,[1]=0,[2]=5,[3]=5}},
            {15, 1, "BOTTOM", "StatusTrackingBarManager", "BOTTOM", 0, 0, {[3]=10}},
            {15, 2, "BOTTOM", "StatusTrackingBarManager", "BOTTOM", 0, 10, {[3]=10}},
            {16, nil, "RIGHT", "UIParent", "RIGHT", 0, 0, {[0]=5}},
            {18, nil, "RIGHT", "UIParent", "RIGHT", 0, 0, {[0]=10}},
            {24, nil, "BOTTOMLEFT", "UIParent", "BOTTOM", -240, 46, {}},
        })
        classic = apply(_G.CopyTable(modern), {
            {3, 1, "TOPLEFT", "UIParent", "TOPLEFT", -1, 0, {[16]=0}},
            {3, 2, "TOPLEFT", "UIParent", "TOPLEFT", 232, 0, {[16]=0,[2]=0}},
            {3, 3, "TOPLEFT", "UIParent", "TOPLEFT", 174, -178, {[16]=0,[2]=0,[3]=0}},
        })
    else
        modern = apply({}, {
            {0, 1, "BOTTOMRIGHT", "MicroMenuContainer", "BOTTOMLEFT", -4.5, -4, {[0]=0,[1]=1,[2]=12,[3]=5,[4]=2,[6]=0,[8]=0,[9]=1}, 0, nil},
            {0, 2, "BOTTOM", "UIParent", "BOTTOM", 0, 0, {[0]=0,[1]=1,[2]=12,[3]=5,[4]=2,[5]=0,[9]=1}, 22, nil},
            {0, 3, "BOTTOM", "UIParent", "BOTTOM", 0, 0, {[0]=0,[1]=1,[2]=12,[3]=5,[4]=2,[5]=0,[9]=1}, 606, true},
            {0, 4, "RIGHT", "UIParent", "RIGHT", -5, -77, {[0]=1,[1]=1,[2]=12,[3]=5,[4]=2,[5]=0,[9]=1}},
            {0, 5, "RIGHT", "UIParent", "RIGHT", -5, -77, {[0]=1,[1]=1,[2]=12,[3]=5,[4]=2,[5]=0,[9]=1}},
            {0, 6, "TOP", "UIParent", "CENTER", 0, 0, {[0]=0,[1]=1,[2]=12,[3]=5,[4]=2,[5]=0,[9]=1}},
            {0, 7, "TOP", "UIParent", "CENTER", 0, -50, {[0]=0,[1]=1,[2]=12,[3]=5,[4]=2,[5]=0,[9]=1}},
            {0, 8, "TOP", "UIParent", "CENTER", 0, -100, {[0]=0,[1]=1,[2]=12,[3]=5,[4]=2,[5]=0,[9]=1}},
            {0, 11, "BOTTOM", "UIParent", "BOTTOM", 0, -4, {[0]=0,[1]=1,[3]=5,[4]=2}, 30, nil},
            {0, 12, "BOTTOM", "UIParent", "BOTTOM", 0, -4, {[0]=0,[1]=1,[3]=5,[4]=2,[9]=0}, 30, nil},
            {0, 13, "BOTTOM", "UIParent", "BOTTOM", 0, -4, {[0]=0,[1]=1,[3]=5,[4]=2}, 30, nil},
            {1, nil, "CENTER", "UIParent", "CENTER", 0, 0, {[0]=0,[1]=0,[2]=0}},
            {2, nil, "TOPRIGHT", "UIParent", "TOPRIGHT", 0, 0, {[0]=0,[1]=0,[2]=5,[3]=5}},
            {3, 1, "BOTTOMRIGHT", "UIParent", "BOTTOM", -300, 250, {[16]=0,[1]=0}},
            {3, 2, "BOTTOMLEFT", "UIParent", "BOTTOM", 300, 250, {[16]=0,[2]=0}},
            {3, 3, "BOTTOMLEFT", "UIParent", "BOTTOM", 520, 265, {[16]=0,[2]=0,[3]=0}},
            {3, 4, "TOPLEFT", "CompactRaidFrameManager", "TOPRIGHT", 0, -7, {[10]=26,[11]=8,[12]=0,[14]=1,[16]=0,[18]=0,[19]=5,[20]=100,[21]=5,[22]=5,[4]=0,[5]=0,[6]=0}},
            {3, 5, "TOPLEFT", "CompactRaidFrameManager", "TOPRIGHT", 0, -5, {[10]=26,[11]=8,[12]=0,[13]=0,[14]=0,[15]=5,[16]=0,[18]=0,[19]=5,[20]=100,[21]=5,[22]=5,[9]=0}},
            {3, 6, "RIGHT", "UIParent", "RIGHT", 0, 0, {[16]=0,[3]=0,[7]=1}},
            {3, 7, "RIGHT", "UIParent", "RIGHT", 0, 0, {[10]=26,[11]=8,[12]=0,[17]=1,[18]=0,[19]=5,[20]=100,[21]=5,[22]=5}},
            {3, 8, "CENTER", "UIParent", "CENTER", 0, 0, {[16]=0}},
            {4, nil, "BOTTOM", "UIParent", "BOTTOM", 0, -4, {}},
            {5, nil, "BOTTOM", "UIParent", "BOTTOM", 0, -4, {}},
            {6, 1, "TOPRIGHT", "UIParent", "TOPRIGHT", -255, -10, {[0]=0,[1]=0,[2]=0,[3]=11,[5]=5,[6]=5}},
            {6, 2, "TOPRIGHT", "UIParent", "TOPRIGHT", -270, -155, {[0]=0,[10]=1,[1]=0,[2]=0,[4]=8,[5]=5,[6]=5}},
            {6, 3, "TOP", "UIParent", "TOP", 0, -25, {[0]=0,[1]=0,[2]=1,[3]=11,[5]=5,[6]=5,[8]=0,[9]=100}},
            {7, nil, "BOTTOM", "UIParent", "BOTTOM", 0, -4, {}},
            {8, nil, "BOTTOMLEFT", "UIParent", "BOTTOMLEFT", 35, 145, {[0]=4,[1]=30,[2]=1,[3]=70}},
            {9, nil, "BOTTOM", "UIParent", "BOTTOM", 0, -4, {}, 30, nil},
            {10, nil, "TOPLEFT", "UIParent", "TOPLEFT", 16, -116, {}},
            {11, nil, "BOTTOMRIGHT", "UIParent", "BOTTOMRIGHT", -9, 85, {}},
            {12, nil, "TOPRIGHT", "UIParent", "TOPRIGHT", -110, -275, {[0]=40,[1]=0,[2]=0}},
            {13, nil, "BOTTOM", "UIParent", "BOTTOM", 116.5, 6, {[0]=0,[1]=0,[2]=6}},
            {14, nil, "BOTTOMLEFT", "MicroMenuContainer", "BOTTOMRIGHT", 7, -4, {[0]=0,[1]=0,[2]=5}},
            {15, 1, "BOTTOM", "UIParent", "BOTTOM", 0, 0, {[3]=10}},
            {15, 2, "BOTTOM", "UIParent", "BOTTOM", 0, 17, {[3]=10}, nil, false},
            {16, nil, "RIGHT", "UIParent", "RIGHT", 0, 0, {[0]=5}},
            {17, nil, "TOP", "UIParent", "TOP", 0, -100, {[0]=0}},
            {18, nil, "RIGHT", "UIParent", "RIGHT", 0, 0, {[0]=10}},
            {19, nil, "BOTTOM", "UIParent", "BOTTOM", 0, 0, {[0]=0}},
            {20, 1, "BOTTOM", "UIParent", "BOTTOM", 0, 310, {[0]=0,[10]=1,[1]=12,[2]=1,[3]=5,[4]=2,[5]=100,[6]=0,[8]=1,[9]=1}},
            {20, 2, "BOTTOM", "UIParent", "BOTTOM", 0, 240, {[0]=0,[10]=1,[1]=7,[2]=1,[3]=5,[4]=2,[5]=100,[6]=0,[8]=1,[9]=1}},
            {20, 3, "BOTTOM", "UIParent", "BOTTOM", 0, 370, {[0]=0,[10]=1,[1]=1,[2]=1,[3]=5,[4]=5,[5]=100,[6]=0,[8]=1,[9]=1}},
            {20, 4, "BOTTOM", "UIParent", "BOTTOM", 420, 430, {[0]=1,[10]=1,[11]=100,[1]=1,[2]=0,[3]=5,[4]=5,[5]=100,[6]=0,[7]=0,[8]=1,[9]=1}},
            {21, nil, "BOTTOM", "UIParent", "BOTTOM", -410, 380, {[0]=0,[10]=0,[11]=0,[12]=5,[13]=0,[14]=0,[2]=0,[3]=0,[4]=5,[5]=5,[6]=0,[7]=100,[8]=0,[9]=3}},
            {22, 1, "BOTTOMRIGHT", "UIParent", "BOTTOM", -457, 336, {[0]=1,[10]=0,[11]=0,[12]=50,[13]=2,[1]=1,[2]=0,[3]=5,[4]=5,[5]=0,[6]=50,[7]=1,[8]=2,[9]=1}},
            {22, 2, "TOP", "UIParent", "TOP", 0, -40, {[3]=5,[4]=5,[6]=50,[7]=0,[8]=2}},
            {22, 3, "TOP", "UIParent", "TOP", 0, -90, {[3]=5,[4]=5,[6]=50,[7]=0,[8]=2}},
            {22, 4, "TOP", "UIParent", "TOP", 0, -130, {[3]=5,[4]=5,[6]=50,[7]=0,[8]=2}},
            {23, nil, "TOPLEFT", "UIParent", "TOPLEFT", 0, 0, {[0]=0,[10]=1,[11]=5,[12]=50,[1]=0,[2]=1,[3]=200,[4]=20,[5]=2,[6]=50,[8]=1,[9]=1}},
            {24, nil, "TOP", "UIParent", "TOP", 0, -182, {}},
            {25, nil, "RIGHT", "UIParent", "BOTTOM", -28, 128, {}, 30, nil},
            {26, 1, "RIGHT", "MainActionBar", "LEFT", 30, 5, {[0]=0}},
            {26, 2, "LEFT", "BagsBar", "RIGHT", -30, 5, {[0]=0}},
            {27, nil, "CENTER", "Minimap", "CENTER", -68, -68, {[0]=10}},
            {28, nil, "CENTER", "UIParent", "CENTER", 0, 0, {[0]=5}},
            {29, 1, "BOTTOM", "UIParent", "BOTTOM", 0, 450, {[0]=5,[1]=50,[2]=0,[3]=213,[4]=15,[5]=1,[6]=1}},
            {29, 2, "BOTTOM", "UIParent", "BOTTOM", 0, 425, {[0]=5,[1]=50,[2]=0,[3]=213,[4]=15,[5]=1,[6]=1}},
            {29, 3, "BOTTOM", "UIParent", "BOTTOM", 0, 400, {[0]=5,[1]=50,[2]=0,[3]=213,[4]=15,[5]=1,[6]=1}},
        })
        classic = apply(_G.CopyTable(modern), {
            {3, 1, "TOPLEFT", "UIParent", "TOPLEFT", 4, -4, {[16]=0,[1]=0}},
            {3, 2, "TOPLEFT", "UIParent", "TOPLEFT", 250, -4, {[16]=0,[2]=0}},
            {3, 3, "TOPLEFT", "UIParent", "TOPLEFT", 500, -240, {[16]=0,[2]=0,[3]=0}},
            {8, nil, "BOTTOMLEFT", "UIParent", "BOTTOMLEFT", 35, 145, {[0]=4,[1]=30,[2]=1,[3]=20}},
        })
        gamepad = apply(_G.CopyTable(modern), {
            {1, nil, "BOTTOM", "GamepadMainActionBarFrame", "TOP", 0, 20, {[0]=0,[1]=0,[2]=0}},
            {3, 1, "BOTTOMRIGHT", "UIParent", "BOTTOM", -185, 295, {[16]=0,[1]=0}},
            {3, 2, "BOTTOMLEFT", "UIParent", "BOTTOM", 185, 295, {[16]=0,[2]=1}},
            {3, 3, "BOTTOMLEFT", "UIParent", "BOTTOM", 386, 316, {[16]=0,[2]=0,[3]=0}},
            {3, 4, "TOPLEFT", "CompactRaidFrameManager", "TOPRIGHT", 30, -170, {[10]=0,[11]=0,[12]=0,[14]=1,[16]=0,[18]=0,[19]=5,[20]=100,[21]=5,[22]=5,[4]=0,[5]=0,[6]=0}},
            {3, 5, "TOPLEFT", "CompactRaidFrameManager", "TOPRIGHT", 30, -150, {[10]=0,[11]=0,[12]=0,[13]=0,[14]=0,[15]=5,[16]=0,[18]=0,[19]=5,[20]=100,[21]=5,[22]=5,[9]=0}},
            {3, 7, "RIGHT", "UIParent", "RIGHT", 0, 0, {[10]=0,[11]=0,[12]=0,[17]=1,[18]=0,[19]=5,[20]=100,[21]=5,[22]=5}},
            {8, nil, "BOTTOMLEFT", "UIParent", "BOTTOMLEFT", 55, 90, {[0]=4,[1]=30,[2]=1,[3]=20}},
            {11, nil, "BOTTOMRIGHT", "UIParent", "BOTTOMRIGHT", -9, 9, {}},
            {15, 1, "BOTTOM", "StatusTrackingBarManager", "BOTTOM", 0, 0, {[3]=10}},
            {15, 2, "BOTTOM", "StatusTrackingBarManager", "BOTTOM", 0, 17, {[3]=10}},
            {29, 1, "BOTTOM", "UIParent", "BOTTOM", 0, 450, {[0]=5,[1]=50,[2]=0,[3]=120,[4]=6,[5]=1,[6]=1}},
            {29, 2, "BOTTOM", "UIParent", "BOTTOM", 0, 425, {[0]=5,[1]=50,[2]=0,[3]=120,[4]=6,[5]=1,[6]=1}},
            {29, 3, "BOTTOM", "UIParent", "BOTTOM", 0, 400, {[0]=5,[1]=50,[2]=0,[3]=120,[4]=6,[5]=1,[6]=1}},
            {30, nil, "BOTTOM", "UIParent", "BOTTOM", 0, 110, {[0]=0,[1]=1,[2]=0,[3]=1,[4]=1}},
        })
        for index = 1, 8 do gamepad[0][index] = nil end
    end
    return modern, classic, gamepad
end

-- Blizzard_EditMode/Shared/EditModePresetLayout{SystemUtils,sManager}.lua
local function presetLayouts(defs, env, era)
    local g, m, maps = _G, {}, {}
    defs["EditModeSystemUtil.GetSystems"] = function(map)
        local rows = {}
        local function add(system, index, entry)
            local settings = {}
            for key, value in pairs(entry.settings) do settings[#settings+1] = { setting = key, value = value } end
            rows[#rows+1] = { system = system, systemIndex = index, anchorInfo = entry.anchorInfo,
                settings = settings, isInDefaultPosition = true }
        end
        for system, entry in pairs(map) do
            if entry.settings then add(system, nil, entry)
            else for index, sub in pairs(entry) do add(system, index, sub) end end
        end
        return rows
    end
    function m:GetCopyOfPresetLayouts() return g.CopyTable(self.presetLayoutInfo) end
    function m:GetCopyOfOverrideLayouts() return g.CopyTable(self.overrideLayoutInfo) end
    function m:GetModernSystemMap() return g.EDIT_MODE_MODERN_SYSTEM_MAP end
    function m:GetModernSystems() return self.presetLayoutInfo[1].systems end
    if not era then
        function m:GetGamepadSystemMap() return g.EDIT_MODE_GAMEPAD_SYSTEM_MAP end
        function m:GetGamepadSystems() return self.presetLayoutInfo[3].systems end
    end
    local function entry(map, system, index) return index and map[system][index] or map[system] end
    local function default(system, index)
        local layout = era and g.Constants.EditModeLayoutConsts.EditModeDefaultLayout or g.C_EditMode.GetEditModeDefaultLayout()
        return entry(maps[layout], system, index)
    end
    function m:GetDefaultSystemAnchorInfo(system, index) return g.CopyTable(default(system, index).anchorInfo) end
    function m:GetAllDefaultSettingsForSystem(system, index) return g.CopyTable(default(system, index).settings) end
    function m:GetDefaultSettingForSystem(system, index, setting) return default(system, index).settings[setting] end
    function m:GetPresetLayoutMapByIndex(layout) return maps[layout] end
    function m:GetOverrideLayoutByMapIndex(layout) return (g.EDIT_MODE_OVERRIDE_LAYOUT_MAP or {})[layout] end
    function m:GetPresetLayoutSystemAnchorInfo(layout, system, index)
        local map = self:GetPresetLayoutMapByIndex(layout)
        if map then return g.CopyTable(entry(map, system, index).anchorInfo) end
    end
    function m:GetOverrideLayoutSystemAnchorInfo(layout, system, index)
        local map = self:GetOverrideLayoutByMapIndex(layout)
        if map then return g.CopyTable(entry(map, system, index).anchorInfo) end
    end
    for key, fn in pairs(m) do defs["EditModePresetLayoutManager." .. key] = fn end
    local after = env.after9
    env.after9 = function()
        after()
        local manager = g.EditModePresetLayoutManager
        if manager.GetModernSystemMap ~= m.GetModernSystemMap then return end
        local modern, classic, gamepad = presetMaps(era)
        g.EDIT_MODE_MODERN_SYSTEM_MAP, g.EDIT_MODE_CLASSIC_SYSTEM_MAP = modern, classic
        if gamepad then g.EDIT_MODE_GAMEPAD_SYSTEM_MAP = gamepad end
        manager.presetLayoutInfo, manager.overrideLayoutInfo = {}, g.EDIT_MODE_OVERRIDE_LAYOUTS or {}
        local function add(name, map, label)
            local index = g.Enum.EditModePresetLayouts[name]
            maps[index] = map
            local layout = { layoutIndex=index, layoutName=label, layoutType=g.Enum.EditModeLayoutType.Preset,
                systems=g.EditModeSystemUtil.GetSystems(map) }
            if not era then layout.interfaceStyle = g.Enum.InputDeviceInterfaceType[name == "Gamepad" and "Gamepad" or "Mkb"] end
            table.insert(manager.presetLayoutInfo, layout)
        end
        add("Modern", modern, g.LAYOUT_STYLE_MODERN)
        add("Classic", classic, g.LAYOUT_STYLE_CLASSIC)
        if gamepad then add("Gamepad", gamepad, g.LAYOUT_STYLE_GAMEPAD) end
    end
end

-- Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua and Blizzard_TokenUI/Camelot.
local function bagSettings(defs, early, env)
    local g, b, filters, labels, icons = _G, {}, {}, {}, {}
    local function frames(bagsOnly)
        local out = {}
        if g.ContainerFrameSettingsManager:IsUsingCombinedBags() then
            out[1] = g.ContainerFrameCombinedBags
            if bagsOnly then return ipairs(out) end
        end
        for i = 1, bagsOnly and g.Constants.InventoryConstants.NumBagSlots or g.NUM_CONTAINER_FRAMES do
            out[#out+1] = g.ContainerFrameContainer.ContainerFrames[i]
        end
        return ipairs(out)
    end
    function defs.ContainerFrameUtil_EnumerateContainerFrames() return frames(false) end
    function defs.ContainerFrameUtil_EnumerateBagFrames() return frames(true) end
    function defs.ContainerFrameUtil_GetShownFrameForID(id)
        for i, frame in g.ContainerFrameUtil_EnumerateContainerFrames() do
            if frame:IsShown() and (not id or frame:MatchesBagID(id)) then return frame, i end
        end
    end
    function defs.ContainerFrame_IsReagentBag(id) return id == 5 end
    function defs.ContainerFrame_CanContainerUseFilterMenu(id)
        local e = g.Enum.BagIndex
        if id == e.Backpack or g.ContainerFrame_IsReagentBag(id)
            or (id >= e.CharacterBankTab_1 and id <= e.CharacterBankTab_9)
            or (id >= e.AccountBankTab_1 and id <= e.AccountBankTab_9) then return false end
        return not g.IsInventoryItemProfessionBag("player", g.C_Container.ContainerIDToInventoryID(id))
    end
    function defs.ContainerFrameUtil_EnumerateBagGearFilters() return ipairs(filters) end
    function defs.ContainerFrameUtil_ConvertFilterFlagsToList(mask)
        if not mask then return end
        local list = {}
        for _, flag in ipairs(filters) do
            if g.FlagsUtil.IsSet(mask, flag) then list[#list+1] = labels[flag] end
        end
        if #list > 0 then return table.concat(list, g.LIST_DELIMITER) end
    end
    function b:QueryFilterFlags(id)
        local mask = 0
        for _, flag in g.ContainerFrameUtil_EnumerateBagGearFilters() do
            mask = g.FlagsUtil.Combine(mask, flag, g.C_Container.GetBagSlotFlag(id, flag))
        end
        return mask
    end
    function b:GetFilterFlags(id)
        if not g.ContainerFrame_CanContainerUseFilterMenu(id) then return end
        self.filterFlags = self.filterFlags or {}
        if self.filterFlags[id] == nil then self.filterFlags[id] = self:QueryFilterFlags(id) end
        return self.filterFlags[id]
    end
    function b:GenerateFilterList(id)
        local mask = self:GetFilterFlags(id)
        if mask then return g.ContainerFrameUtil_ConvertFilterFlagsToList(mask) end
    end
    function b:SetFilterFlag(id, flag, enabled)
        self.filterFlags = self.filterFlags or {}
        self.filterFlags[id] = g.FlagsUtil.Combine(self.filterFlags[id] or 0, flag, enabled)
        for _, frame in g.ContainerFrameUtil_EnumerateContainerFrames() do
            if frame:GetBagID() == id then frame:UpdateFilterIcon(); break end
        end
    end
    function b:ClearFilterFlag(id)
        self.filterFlags = self.filterFlags or {}
        self.filterFlags[id] = nil
    end
    function b:MarkBagsShownDirty() self.bagsShown = nil end
    function b:GetBagsShown()
        if not self.bagsShown then
            self.bagsShown = {}
            for _, frame in g.ContainerFrameUtil_EnumerateContainerFrames() do
                if frame:IsShown() then table.insert(self.bagsShown, frame) end
            end
        end
        return self.bagsShown
    end
    function b:MarkBagSetupDirty()
        self.bagSetupDirty = true
        self:MarkBagsShownDirty()
    end
    function b:GetTokenTracker(container)
        if self.TokenTrackerOwner == container then return self.TokenTracker end
        return nil
    end
    function b:GetTokenTrackerIfShown(container)
        local tracker = self:GetTokenTracker(container)
        return tracker and tracker:ShouldShow() and container:IsShown() and tracker
    end
    function b:SetTokenTrackerOwner(container)
        self.TokenTrackerOwner = container
        container:SetTokenTracker(self.TokenTracker)
        self.TokenTracker:MarkDirty()
    end
    function b:SetMoneyFrameOwner(container)
        self.MoneyFrameOwner = container
        container:UpdateMoneyFrame()
    end
    function b:SetupBagsCombined()
        self:SetTokenTrackerOwner(g.ContainerFrameCombinedBags)
        self:SetMoneyFrameOwner(g.ContainerFrameCombinedBags)
    end
    function b:SetupBagsIndividual()
        self:SetTokenTrackerOwner(g.ContainerFrame1)
        self:SetMoneyFrameOwner(g.ContainerFrame1)
    end
    function b:CheckBagSetup()
        if self.bagSetupDirty then
            if self:IsUsingCombinedBags() then self:SetupBagsCombined() else self:SetupBagsIndividual() end
        end
        self.bagSetupDirty = false
    end
    function b:AddCheckReopenBag(id)
        self.checkReopenBags = self.checkReopenBags or {}
        table.insert(self.checkReopenBags, id)
    end
    function b:ClearCheckReopenBags() self.checkReopenBags = nil end
    function b:CheckReopenBags()
        if not self.checkReopenBags then return end
        local ids = {}
        for _, id in ipairs(self.checkReopenBags) do
            if g.ContainerFrame_GetContainerNumSlots(id) > 0 then
                ids[self:IsUsingCombinedBags(id) and g.Enum.BagIndex.Backpack or id] = true
            end
        end
        for id in pairs(ids) do g.OpenBag(id) end
        self:ClearCheckReopenBags()
    end
    function b:OnBagClosed(id, container)
        if not container:MatchesBagID(id) then return end
        if g.IsBagOpen(id) then self:AddCheckReopenBag(id) end
        if id ~= 0 and g.IsBagOpen(0) then self:AddCheckReopenBag(0) end
        g.CloseBag(id)
    end
    function b:OnBagContainerUpdate(container)
        if self:IsUsingCombinedBags() and container:IsCombinedBagContainer() then
            self:MarkBagSetupDirty()
            self:OnBagClosed(0, container)
        end
        self:CheckReopenBags()
    end
    function b:OnCombinedBagSettingChanged(combined)
        if g.InputUtil.IsGamepadUIEnabled() then self:SetUsingCombinedBags(combined); return end
        self:MarkBagSetupDirty()
        local ids = {}
        if g.IsAnyBagOpen() then
            for _, frame in ipairs(self:GetBagsShown()) do frame:GetContainedBagIDs(ids) end
            g.CloseAllBags()
        end
        self:SetUsingCombinedBags(combined)
        for _, id in ipairs(ids) do g.OpenBag(id) end
    end
    function b:OnAddonLoaded(name)
        if name ~= "Blizzard_TokenUI" then return end
        g.EventRegistry:UnregisterFrameEventAndCallback("ADDON_LOADED", self)
        self.TokenTracker = g.BackpackTokenFrame or g.CreateFrame("Frame", "BackpackTokenFrame", g.UIParent, "BackpackTokenFrameTemplate")
    end
    function b:Init()
        self.bagSetupDirty = true
        local registry = g.EventRegistry
        registry:RegisterFrameEventAndCallback("ADDON_LOADED", self.OnAddonLoaded, self)
        registry:RegisterFrameEventAndCallback("USE_COMBINED_BAGS_CHANGED", self.OnCombinedBagSettingChanged, self)
        registry:RegisterFrameEventAndCallback("VARIABLES_LOADED", function()
            self:OnCombinedBagSettingChanged(g.GetCVarBool("combinedBags"))
            registry:UnregisterFrameEventAndCallback("VARIABLES_LOADED", self)
        end, self)
    end
    -- Loaded ContainerFrame.lua closes over its private OpenBag/CloseBag and frame list.
    -- Route those transitions through the same bagPanels and tracker as public callers.
    local shared = { Init=true, OnAddonLoaded=true, OnCombinedBagSettingChanged=true, OnBagClosed=true,
        CheckReopenBags=true, GetBagsShown=true }
    for key, fn in pairs(b) do
        local target = shared[key] and early or defs
        target["ContainerFrameSettingsManager." .. key] = fn
    end
    for _, key in ipairs({"ContainerFrameUtil_EnumerateContainerFrames", "ContainerFrameUtil_EnumerateBagFrames", "ContainerFrameUtil_GetShownFrameForID"}) do
        early[key], defs[key] = defs[key], nil
    end
    local after = env.after9
    env.after9 = function()
        after()
        local manager = g.ContainerFrameSettingsManager
        local flags = g.Enum.BagSlotFlags
        filters = { flags.ClassEquipment, flags.ClassConsumables, flags.ClassProfessionGoods, flags.ClassJunk,
            flags.ClassQuestItems, flags.ClassReagents }
        local names = {"EQUIPMENT", "CONSUMABLES", "PROFESSION_GOODS", "JUNK", "QUEST_ITEMS", "REAGENTS"}
        local atlas = {"equipment", "consumables", "profession-goods", "junk", "questitem", "reagents"}
        for i, flag in ipairs(filters) do labels[flag], icons[flag] = g["BAG_FILTER_" .. names[i]], "bags-icon-" .. atlas[i] end
        -- The census has named frames but lacks the XML container registry and their OnShow/OnHide bindings.
        local function dirty() manager:MarkBagsShownDirty() end
        local container = g.ContainerFrameContainer
        container.ContainerFrames = rawget(container, "ContainerFrames") or {}
        for i = 0, g.NUM_CONTAINER_FRAMES do
            local combined = i == 0
            local f = combined and g.ContainerFrameCombinedBags or g["ContainerFrame" .. i]
            if not combined then g.ContainerFrameContainer.ContainerFrames[i] = f end
            f:HookScript("OnShow", dirty)
            f:HookScript("OnHide", dirty)
            function f:IsCombinedBagContainer() return combined end
            function f:GetBagID() return self:GetID() end
            function f:MatchesBagID(id)
                if combined then return id >= 0 and id <= g.ENDING_BAG_INDEX end
                return self:GetBagID() == id
            end
            -- ContainerFrameMixin:UpdateItemSlots allocates in descending bag
            -- and slot order. Build the stock pool on first enumeration.
            function f:EnumerateValidItems()
                local items, count = rawget(self,"Items") or {}, 0
                self.Items = items
                local first, last = self:GetBagID(), self:GetBagID()
                if combined then first, last = g.ENDING_BAG_INDEX, g.STARTING_BAG_INDEX end
                for bag = first, last, -1 do
                    local size = g.ContainerFrame_GetContainerNumSlots(bag)
                    for slot = size, 1, -1 do
                        count = count + 1
                        local button = items[count]
                        if not button then
                            button = g.CreateFrame("ItemButton", nil, self, "ContainerFrameItemButtonTemplate")
                            button.containerFrame = self
                            function button:GetBagID() return self.bagID end
                            items[count] = button
                        end
                        button.bagID = bag
                        button:SetID(slot)
                        button:Show()
                    end
                end
                for j = #items, count+1, -1 do items[j]:Hide(); items[j] = nil end
                return ipairs(items)
            end
            function f:UpdateIfShown()
                if self:IsShown() then self:Update() end
            end
            function f:Update()
                self:UpdateFilterIcon()
                for _, b in self:EnumerateValidItems() do
                    local item = g.C_Container.GetContainerItemInfo(b:GetBagID(), b:GetID()) or {}
                    g.SetItemButtonTexture(b, item.iconFileID)
                    g.SetItemButtonCount(b, item.stackCount)
                    g.SetItemButtonDesaturated(b, item.isLocked)
                    b.hasItem, b.readable = item.iconFileID and 1 or nil, item.isReadable
                    b.matchesSearch = not item.isFiltered
                end
                g.EventRegistry:TriggerEvent("ItemButton.UpdateItemContextMatching", self:GetBagID())
            end
            function f:GetContainedBagIDs(ids)
                if not combined then table.insert(ids, self:GetBagID()); return end
                for bag = 0, g.NUM_TOTAL_BAG_FRAMES do table.insert(ids, bag) end
                if g.C_ActionBar.ShouldShowKeyring() then table.insert(ids, g.KEYRING_CONTAINER) end
            end
            function f:SetTokenTracker(tracker)
                tracker:SetParent(self)
                tracker:SetIsCombinedInventory(combined)
            end
            function f:UpdateMoneyFrame()
                local info = g.C_XMLUtil.GetTemplateInfo("SmallMoneyFrameTemplate")
                self.MoneyFrame:SetHeight(combined and 16 or info and info.height or 13)
            end
            function f:UpdateFilterIcon()
                if combined then return end
                local mask, icon = manager:GetFilterFlags(self:GetBagID())
                for _, flag in ipairs(filters) do
                    if mask and g.FlagsUtil.IsSet(mask, flag) then icon = icon and "bags-icon-multiple" or icons[flag] end
                end
                self.FilterIcon:SetShown(icon ~= nil)
                if icon then self.FilterIcon.Icon:SetAtlas(icon) end
            end
        end
        local tracker = g.BackpackTokenFrame
        function tracker:MarkDirty() self.dirty = true end
        function tracker:SetIsCombinedInventory(value) self.isCombined = value end
        function tracker:ShouldShow()
            if self.numWatchedTokens then return self.numWatchedTokens > 0 end
            return g.C_CurrencyInfo.GetBackpackCurrencyInfo(1) ~= nil
        end
        manager.TokenTracker = tracker
        if manager.Init == b.Init then manager:Init() end
    end
end

-- Blizzard_UIPanels_Game/Classic and Mainline/ItemRef.lua and ItemRef.xml.
local function itemReferences(defs, env, era)
    local g = _G
    -- ColorManager reads the active palette after any quality overrides.
    defs["ColorManager.GetColorDataForItemQuality"] = function(quality) return g.ITEM_QUALITY_COLORS[quality] end
    local colors = {
        quest = "ffff00", achievement = "ffff00", talent = "4e96f7", trade = "ffd000",
        enchant = "ffd000", instancelock = "ff8000", journal = "66bbff", battlePetAbil = "4e96f7",
        battlepet = "ffd200", nonbattlepet = "ffd200", garrmission = "ffff00", transmogillusion = "ff80ff",
        transmogappearance = "ff80ff", transmogset = "ff80ff",
    }
    if not era then
        colors.customset, colors.worldmap, colors.layout = "ff80ff", "ffff00", "ff80ff"
    end
    function defs.GetFixedLink(text, quality)
        if text:find("|c", 1, true) then return text end
        local kind = text:match("|H([^:|]+)")
        local hex = colors[kind] or (kind == "talentbuild" and colors.talent)
        local q = quality and g.ITEM_QUALITY_COLORS[quality]
        local prefix = q and q.hex or hex and "|cff" .. hex
        if not prefix then return text end
        return (text:gsub("(|H.+|h.+|h)", prefix .. "%1|r", 1))
    end
    function defs.SetItemRef(link, text, button, frame)
        local result = g.LinkUtil.ProcessLink(link, text, { button = button, frame = frame })
        if result == g.LinkProcessorResponse.Handled then return end
        if g.IsModifiedClick() then
            g.HandleModifiedItemClick(g.GetFixedLink(text))
            return
        end
        local tip = g.ItemRefTooltip
        g.ShowUIPanel(tip)
        if not tip:IsShown() then tip:SetOwner(g.UIParent, "ANCHOR_PRESERVE") end
        if era then tip:SetHyperlink(link) else tip:ItemRefSetHyperlink(link) end
    end
    -- Source padding arithmetic assumes XML layout has resolved both sides of the close button.
    local function itemRefSetHyperlink(tip, link)
        tip:SetPadding(0, 0)
        tip:SetHyperlink(link)
        local title = tip:GetLeftLine(1)
        local right, left = call(title, "GetRight"), call(tip.CloseButton, "GetLeft")
        if right and left and right > left then tip:SetPadding(16, 0) end
    end
    defs["ItemRefTooltipMixin.ItemRefSetHyperlink"] = itemRefSetHyperlink
    local after = env.after9
    env.after9 = function()
        after()
        local tip = g.ItemRefTooltip
        if not tip then return end
        if tip:GetNumPoints() == 0 then tip:SetPoint("BOTTOM", g.UIParent, "BOTTOM", 0, 80) end
        if not era then tip.ItemRefSetHyperlink = itemRefSetHyperlink end
    end
end

-- Vanilla and Camelot CharacterFrame.lua/xml and Classic and Camelot FriendsFrame.lua.
local function characterPanels(defs, env, era)
    local g = _G
    local modes = { PaperDollFrame = 1, ReputationFrame = 2, SkillsFrame = 3, PVPRankFrame = 4, TokenFrame = 5, StatisticsFrame = 6 }
    local after = env.after9
    env.after9 = function()
        after()
        for index, name in ipairs(g.CHARACTERFRAME_SUBFRAMES or {}) do
            -- Camelot XML frame IDs put currency third, while the mode buttons put skills third.
            call(g[name], "SetID", index)
        end
    end
    env.frames9.CharacterFrame = { selectedTab = 1 }
    env.frames9.FriendsFrame = { selectedTab = 1 }
    local function showSubFrame(name)
        for _, other in ipairs(g.CHARACTERFRAME_SUBFRAMES or {}) do
            if other ~= name then call(g[other], "Hide") end
        end
        for _, other in ipairs(g.CHARACTERFRAME_SUBFRAMES or {}) do
            if other == name then call(g[other], "Show") end
        end
    end
    if era then
        defs.CharacterFrame_ShowSubFrame = showSubFrame
    else
        local function show(self, name)
            self.activeSubframe = name
            showSubFrame(name)
        end
        defs["CharacterFrameMixin.ShowSubFrame"] = show
        env.frames9.CharacterFrame.ShowSubFrame = show
        env.frames9.CharacterFrame.RefreshDisplay = function(self)
            self.selectedTab = modes[self.activeSubframe] or self.selectedTab
        end
    end
    function defs.ToggleCharacter(tab, onlyShow)
        local frame, sub = g.CharacterFrame, g[tab]
        if not frame or not sub or sub.hidden then return end
        if era then
            if tab == "PetPaperDollFrame" and not g.HasPetUI() and not sub:IsVisible() then return end
            if tab == "HonorFrame" and not g.HonorSystemEnabled() and not sub:IsVisible() then return end
            g.PanelTemplates_SetTab(frame, sub:GetID())
        elseif g.C_GameRules.IsGameRuleActive(g.Enum.GameRule.CharacterPanelDisabled) then return end
        local shown = frame:IsShown()
        if shown and sub:IsShown() then
            if not onlyShow then g.HideUIPanel(frame) end
        else
            if shown then g.PlaySound(g.SOUNDKIT.IG_CHARACTER_INFO_TAB) end
            if era then g.CharacterFrame_ShowSubFrame(tab) else frame:ShowSubFrame(tab) end
            if not shown then g.ShowUIPanel(frame)
            elseif not era and g.InputUtil.IsGamepadUIEnabled() then frame:UpdateSmartNavFocus() end
        end
        if not era then frame:RefreshDisplay() end
    end
    function defs.ToggleFriendsFrame(tab)
        if g.Kiosk.IsEnabled() then return end
        if era then
            if tab == g.FRIEND_TAB_GUILD and not g.IsInGuild() then return end
        else
            if not g.C_Glue.IsOnGlueScreen() and g.C_GameRules.IsGameRuleActive(g.Enum.GameRule.IngameFriendsListDisabled) then return end
            local social, tabs = g.SocialUIControl, g.SocialUITabType
            if social and social.IsEnabled() then
                if tab == nil and g.C_RecruitAFriend.IsSystemEnabled() and g.HelpTip:IsShowing(g.QuickJoinToastButton, g.RAF_REWARD_TUTORIAL_TEXT) then
                    social.ToggleToTab(tabs.RecruitAFriend)
                elseif not tab then social.Toggle()
                elseif tab == g.FRIEND_TAB_FRIENDS then social.ToggleToTab(tabs.Friends)
                elseif tab == g.FRIEND_TAB_RAID then social.ToggleToTab(tabs.RaidList)
                elseif tab == g.FRIEND_TAB_QUICK_JOIN then social.ToggleToTab(tabs.QuickJoin) end
                return
            end
        end
        local frame = g.FriendsFrame
        if frame:IsShown() and (not tab or tab == g.PanelTemplates_GetSelectedTab(frame)) then
            g.HideUIPanel(frame)
            return
        end
        if tab then g.PanelTemplates_SetTab(frame, tab) end
        if not frame:IsShown() then g.ShowUIPanel(frame)
        elseif era then g.FriendsFrame_OnShow()
        else g.FriendsFrame_OnShow(frame) end
    end
end

return function(env)
    noteError = env.noteError or noteError
    local era = env.client == "era"
    local defs = {}

    ---------------------------------------------------------------- TableUtil
    -- Blizzard_SharedXMLBase/TableUtil.lua. Forever aliases most of these to table.keys, table.values and so on; same results here.
    local function tIndexOf(t, v) for i, x in ipairs(t) do if x == v then return i end end end
    local function tContains(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
    local function GetKeysArray(t) local o = {} for k in pairs(t) do o[#o + 1] = k end return o end
    local function GetValuesArray(t) local o = {} for _, v in pairs(t) do o[#o + 1] = v end return o end
    local function SafePack(...) local t = { ... }; t.n = select("#", ...); return t end
    defs.tIndexOf, defs.tContains, defs.GetKeysArray, defs.GetValuesArray, defs.SafePack = tIndexOf, tContains, GetKeysArray, GetValuesArray, SafePack
    if env.level9 and not era then
        defs["table.keys"], defs["table.values"] = GetKeysArray, GetValuesArray
    end
    defs.SafeUnpack = function(t, startIndex) return unpack(t, startIndex or 1, t.n) end
    defs.GetPairsArray = function(t) local o = {} for k, v in pairs(t) do o[#o + 1] = { key = k, value = v } end return o end
    defs.tInvert = function(t) local o = {} for k, v in pairs(t) do o[v] = k end return o end
    defs.tFilter = function(t, pred, isIndexTable)
        local o = {}
        if isIndexTable then
            for _, v in ipairs(t) do if pred(v) then o[#o + 1] = v end end
        else
            for k, v in pairs(t) do if pred(v) then o[k] = v end end
        end
        return o
    end
    defs.tAppendAll = function(t, added) for _, v in ipairs(added) do table.insert(t, v) end end
    defs.CopyValuesAsKeys = function(t) local o = {} for _, v in ipairs(t) do o[v] = v end return o end
    defs.ContainsIf = function(t, pred) for _, v in pairs(t) do if pred(v) then return true end end return false end
    defs.FindInTableIf = function(t, pred) for k, v in pairs(t) do if pred(v) then return k, v end end end
    -- Moves the last element into the freed slot (tUnorderedRemove = table.removeunordered).
    defs.tUnorderedRemove = function(t, index)
        local n = #t
        if index < 1 or index > n then return nil end
        local v = t[index]
        t[index] = t[n]; t[n] = nil
        return v
    end
    -- Removes the first element equal to item; true when one went (tDeleteItem = table.removevalue; return value unmeasured, chosen (gap M7)).
    defs.tDeleteItem = function(t, item)
        local i = tIndexOf(t, item)
        if i then table.remove(t, i) return true end
        return false
    end
    -- Deep on values to depth, shallow on keys; a key only on the right side makes them differ.
    local function tCompare(a, b, depth)
        depth = depth or 1
        for k, v in pairs(a) do
            if type(v) == "table" then
                local o = b[k]
                if type(o) ~= "table" then return false end
                if depth > 1 and not tCompare(v, o, depth - 1) then return false end
            elseif v ~= b[k] then
                return false
            end
        end
        for k in pairs(b) do if a[k] == nil then return false end end
        return true
    end
    defs.tCompare = tCompare
    defs.TableIsEmpty = function(t) return next(t) == nil end
    defs.CountTable = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
    defs.GetOrCreateTableEntry = function(t, key, default)
        local cur = t[key]
        local isNew = cur == nil
        if isNew then
            if default ~= nil then cur = default else cur = {} end
            t[key] = cur
        end
        return cur, isNew
    end
    defs.CreateTableEnumerator = function(t, minIndex, maxIndex)
        minIndex = minIndex and (minIndex - 1) or 0
        maxIndex = maxIndex or math.huge
        return function(tbl, i)
            i = i + 1
            if i <= maxIndex and tbl[i] ~= nil then return i, tbl[i] end
        end, t, minIndex
    end

    ---------------------------------------------------------------- CallbackRegistryMixin
    -- Blizzard_SharedXMLBase/CallbackRegistry.lua. Per event: a list of { owner, func, bound args }; one entry per owner.
    -- The game keeps these in tables keyed by owner and iterates unordered; a list keeps the order stable (unmeasured, chosen, gap W12).
    local ownerCounter = 0
    local CBR = {}
    local frameListener, boundCallbacks = nil, setmetatable({}, { __mode = "k" })
    local function entries(self, event, make)
        local e = self.callbacks[event]
        if not e and make then e = {}; self.callbacks[event] = e end
        return e
    end
    function CBR:OnLoad()
        self.callbacks = {}
        self.executingEvents = {}
        if env.level9 then self.callbackTables, self.deferredCallbacks = {{}, {}}, {} end
    end
    function CBR:SetUndefinedEventsAllowed(allowed) self.isUndefinedEventAllowed = allowed end
    function CBR:GenerateCallbackEvents(eventTable)
        if not self.Event then self.Event = {} end
        if type(eventTable) ~= "table" then error("CallbackRegistryMixin:GenerateCallbackEvents 'eventTable' requires table type.") end
        for _, name in ipairs(eventTable) do
            if self.Event[name] then error(string.format("CallbackRegistryMixin:GenerateCallbackEvents: event '%s' already exists.", name)) end
            self.Event[name] = name
        end
    end
    function CBR:UnregisterCallback(event, owner)
        if type(event) ~= "string" then error("CallbackRegistryMixin:UnregisterCallback 'event' requires string type.") end
        if owner == nil then error("CallbackRegistryMixin:UnregisterCallback 'owner' is required.") end
        if env.level9 then
            for _, events in pairs(self:GetCallbackTables()) do
                if events[event] then events[event][owner] = nil end
            end
            for _, pending in pairs(self.deferredCallbacks[event] or {}) do pending[owner] = nil end
        end
        local e = self.callbacks and self.callbacks[event]
        if e then
            for i = #e, 1, -1 do if e[i].owner == owner then table.remove(e, i) end end
        end
    end
    -- Returns the owner (a number from a counter when none is given). The callback runs as func(owner, ...bound, ...event args).
    function CBR:RegisterCallback(event, func, owner, ...)
        if type(event) ~= "string" then error("CallbackRegistryMixin::RegisterCallback 'event' requires string type.") end
        if type(func) ~= "function" then error("CallbackRegistryMixin::RegisterCallback 'func' requires function type.") end
        if owner == nil then
            ownerCounter = ownerCounter + 1; owner = ownerCounter
        elseif type(owner) == "number" then
            error("CallbackRegistryMixin:RegisterCallback 'owner' as number is reserved internally.")
        end
        if env.level9 then self:SecureInsertEvent(event) end
        self:UnregisterCallback(event, owner) -- an owner has one callback per event
        local e = entries(self, event, true)
        local bound = SafePack(...)
        if env.level9 then
            local kind = bound.n > 0 and 1 or 2
            local fn = func
            if kind == 1 then
                fn = function(...)
                    local args = {}
                    for i = 1, bound.n do args[i] = bound[i] end
                    for i = 1, select("#", ...) do args[bound.n+i] = select(i, ...) end
                    return func(owner, unpack(args, 1, bound.n + select("#", ...)))
                end
                boundCallbacks[fn] = func
            end
            self:GetMutableCallbacksByEvent(kind, event)[owner] = fn
            e[#e + 1] = { owner = owner }
        else
            e[#e + 1] = { owner = owner, func = func, bound = bound }
        end
        return owner
    end
    function CBR:RegisterCallbackWithHandle(event, func, owner, ...)
        owner = self:RegisterCallback(event, func, owner, ...)
        local cbr = self
        return { Unregister = function() cbr:UnregisterCallback(event, owner) end }
    end
    -- Callbacks run through securecallfunction: an error goes to the error handler and the rest still run.
    function CBR:TriggerEvent(event, ...)
        if type(event) ~= "string" then error("CallbackRegistryMixin:TriggerEvent 'event' requires string type.") end
        if not self.isUndefinedEventAllowed and not (self.Event and self.Event[event]) then
            error(string.format("CallbackRegistryMixin:TriggerEvent event '%s' doesn't exist.", event))
        end
        if env.level9 then
            local closures, funcs = self:GetCallbacksByEvent(1, event), self:GetCallbacksByEvent(2, event)
            if not (closures and next(closures) or funcs and next(funcs)) then return end
            local depth = self.executingEvents[event] or 0
            -- Only the hidden frame forwards a client event. Direct TriggerEvent calls are local notifications.
            local st = env.st
            local observe = depth == 0 and self == _G.EventRegistry and st and frameListener and st.eventListener == frameListener
                and st.currentEvent == event and st.observeListener
            self.executingEvents[event] = depth + 1
            -- Closure callbacks precede plain functions. Keep registration order within each type.
            local owners, seen = {}, {}
            for _, entry in ipairs(self.callbacks[event] or {}) do
                owners[#owners+1], seen[entry.owner] = entry.owner, true
            end
            for kind = 1, 2 do
                local callbacks = closures
                if kind == 2 then callbacks = funcs end
                if callbacks then
                    for owner in pairs(callbacks) do
                        if not seen[owner] then owners[#owners+1], seen[owner] = owner, true end
                    end
                    for _, owner in ipairs(owners) do
                        local fn = callbacks[owner]
                        if fn then
                            local ok, err
                            if observe then observe(boundCallbacks[fn] or fn) end
                            if kind == 1 then ok, err = xpcall(fn, noteError, ...) else ok, err = xpcall(fn, noteError, owner, ...) end
                            if not ok then soft(err) end
                        end
                    end
                end
            end
            if depth == 0 then
                self.executingEvents[event] = nil
                self:ReconcileDeferredCallbacks(event, closures, funcs)
            else self.executingEvents[event] = depth end
            return
        end
        local e = self.callbacks and self.callbacks[event]
        if not e then return end
        local snapshot = {}
        for i, entry in ipairs(e) do snapshot[i] = entry end
        local n = select("#", ...)
        local args = { ... }
        for _, entry in ipairs(snapshot) do
            local still = false
            for _, cur in ipairs(e) do if cur == entry then still = true break end end
            if still then -- one removed by an earlier callback does not run
                local all, c = { entry.owner }, 1
                for i = 1, entry.bound.n do c = c + 1; all[c] = entry.bound[i] end
                for i = 1, n do c = c + 1; all[c] = args[i] end
                local ok, err = xpcall(entry.func, noteError, unpack(all, 1, c))
                if not ok then soft(err) end
            end
        end
    end
    function CBR:UnregisterEvents()
        self.callbacks = {}
        if env.level9 then
            for _, events in pairs(self:GetCallbackTables()) do for event in pairs(events) do events[event] = nil end end
        end
    end
    function CBR:UnregisterEventsByEventTable(eventTable)
        if type(eventTable) ~= "table" then error("CallbackRegistryMixin:UnregisterEventsByEventTable 'eventTable' requires table type.") end
        for event in pairs(eventTable) do
            self.callbacks[event] = nil
            if env.level9 then for _, events in pairs(self:GetCallbackTables()) do events[event] = nil end end
        end
    end
    function CBR:HasRegistrantsForEvent(event)
        if env.level9 then
            for _, events in pairs(self:GetCallbackTables()) do
                if events[event] and next(events[event]) then return true end
            end
            return false
        end
        local e = self.callbacks and self.callbacks[event]
        return e ~= nil and #e > 0
    end
    function CBR.DoesFrameHaveEvent(frame, event) return frame.Event and frame.Event[event] end
    if env.level9 then
        function CBR:GetCallbackTables()
            if not self.callbackTables or not self.callbackTables[1] then CBR.OnLoad(self) end
            return self.callbackTables
        end
        function CBR:GetCallbackTable(kind) return self:GetCallbackTables()[kind] end
        function CBR:GetCallbacksByEvent(kind, event) return self:GetCallbackTable(kind)[event] end
        function CBR:SecureInsertEvent(event)
            assert(type(event) == "string", "event requires string type.")
            for _, events in pairs(self:GetCallbackTables()) do events[event] = events[event] or {} end
        end
        function CBR:GetMutableCallbacksByEvent(kind, event)
            if not self.executingEvents or not self.executingEvents[event] then return self:GetCallbacksByEvent(kind, event) end
            assert(kind == 1 or kind == 2, "callbackType is invalid.")
            local pending = self.deferredCallbacks[event] or {}
            self.deferredCallbacks[event] = pending
            pending[kind] = pending[kind] or {}
            return pending[kind]
        end
        function CBR:CopyDeferredCallbacks(kind, event, target)
            local pending = self.deferredCallbacks[event]
            if pending and pending[kind] then
                for owner, fn in pairs(pending[kind]) do target[owner] = fn end
            end
        end
        function CBR:ReconcileDeferredCallbacks(event, closures, funcs)
            self:CopyDeferredCallbacks(1, event, closures)
            self:CopyDeferredCallbacks(2, event, funcs)
            self.deferredCallbacks[event] = nil
        end
    end
    defs.CallbackRegistryMixin = CBR

    ---------------------------------------------------------------- EventRegistry / EventUtil
    -- Blizzard_SharedXMLBase/GlobalCallbackRegistry.lua: one hidden frame registers each frame event once (counted) and
    -- passes it to TriggerEvent. The frame is made on first use, as CreateFrame is not there at load.
    local ER = fromMixins(CBR)
    ER:OnLoad(); ER:SetUndefinedEventsAllowed(true)
    ER.frameEventCounts = {}
    local function eventFrame(self)
        if type(self.frameEventFrame) ~= "table" or type(self.frameEventFrame.RegisterEvent) ~= "function" then
            local f = _G.CreateFrame("Frame")
            frameListener = function(_, event, ...) self:TriggerEvent(event, ...) end
            f:SetScript("OnEvent", frameListener)
            self.frameEventFrame = f
        end
        return self.frameEventFrame
    end
    function ER:RegisterFrameEvent(frameEvent)
        local f = eventFrame(self)
        local n = self.frameEventCounts[frameEvent] or 0
        if n == 0 then self.frameEventFrame:RegisterEvent(frameEvent) end
        self.frameEventCounts[frameEvent] = n + 1
        if env.level9 then f:SetAttribute(frameEvent, n + 1) end
    end
    function ER:UnregisterFrameEvent(frameEvent)
        local n = self.frameEventCounts[frameEvent] or 0
        if n == 1 and self.frameEventFrame then self.frameEventFrame:UnregisterEvent(frameEvent) end
        self.frameEventCounts[frameEvent] = math.max(n - 1, 0)
        if env.level9 then eventFrame(self):SetAttribute(frameEvent, self.frameEventCounts[frameEvent]) end
    end
    function ER:RegisterFrameEventAndCallback(frameEvent, ...)
        self:RegisterFrameEvent(frameEvent)
        return self:RegisterCallback(frameEvent, ...)
    end
    function ER:RegisterFrameEventAndCallbackWithHandle(frameEvent, ...)
        self:RegisterFrameEvent(frameEvent)
        local h = self:RegisterCallbackWithHandle(frameEvent, ...)
        local reg = self
        return { Unregister = function() reg:UnregisterFrameEvent(frameEvent); h:Unregister() end }
    end
    function ER:UnregisterFrameEventAndCallback(frameEvent, ...)
        self:UnregisterFrameEvent(frameEvent)
        self:UnregisterCallback(frameEvent, ...)
    end
    if env.level9 then
        function ER:GetEventCounts(...)
            local rows = {}
            for i = 1, select("#", ...) do
                local event = select(i, ...)
                rows[i] = event .. " : " .. tostring(self.frameEventCounts[event] or "?")
            end
            return table.concat(rows, "\n")
        end
        if not era then
            ER.onUpdateCallbacksByOwner = {}
            function ER:RegisterForOnUpdate(owner, fn)
                local callbacks = self.onUpdateCallbacksByOwner
                callbacks[owner] = fn
                local f = eventFrame(self)
                if not f:GetScript("OnUpdate") then
                    f:SetScript("OnUpdate", function(_, elapsed)
                        for key, callback in pairs(callbacks) do callback(key, elapsed) end
                    end)
                end
            end
            function ER:UnregisterForOnUpdate(owner)
                self.onUpdateCallbacksByOwner[owner] = nil
                if not next(self.onUpdateCallbacksByOwner) then eventFrame(self):SetScript("OnUpdate", nil) end
            end
        end
    end
    defs.EventRegistry = ER

    -- Blizzard_SharedXML/EventUtil.lua.
    local EU = {}
    -- The callback gets the event's payload; extra arguments must equal the payload's first values (ADDON_LOADED's addon name).
    function EU.RegisterOnceFrameEventAndCallback(frameEvent, callback, ...)
        local handle
        local required = SafePack(...)
        local registry = _G.EventRegistry or ER
        handle = registry:RegisterFrameEventAndCallbackWithHandle(frameEvent, function(_, ...)
            for i = 1, required.n do if select(i, ...) ~= required[i] then return end end
            handle:Unregister()
            callback(...)
        end)
    end
    -- C_AddOns.IsAddOnLoaded answers (loadedOrLoading, loaded); both clients answer two values (measured: CTProbe v14, Era 1.15.9 and Forever 1.60.1); a client that answers one value is read as loaded.
    function EU.ContinueOnAddOnLoaded(addOnName, callback)
        local ca = _G.C_AddOns
        local f = (ca and ca.IsAddOnLoaded) or _G.IsAddOnLoaded
        local a, b
        if f then a, b = f(addOnName) end
        if b == nil then b = a end
        if b then callback() return end
        EU.RegisterOnceFrameEventAndCallback("ADDON_LOADED", callback, addOnName)
    end
    function EU.ContinueOnPlayerLogin(callback)
        if _G.IsLoggedIn and _G.IsLoggedIn() then callback() return end
        EU.RegisterOnceFrameEventAndCallback("PLAYER_LOGIN", callback)
    end
    if env.level9 then
        -- EventUtil.lua, UIParent (Era) and EventImplementation (Forever).
        local callbacks, triggered = {}, false
        local st = env.st or {}
        st.cvarsLoaded = st.loggedIn
        if era then
            if st.loggedIn then _G.UIParent.variablesLoaded = true end
            function EU.AreVariablesLoaded() return _G.GlueParent or _G.UIParent.variablesLoaded end
        end
        function EU.ContinueOnVariablesLoaded(callback)
            if (era and EU.AreVariablesLoaded()) or (not era and not _G.InGlue() and _G.C_CVar.AreCVarsLoaded()) then
                callback()
            else
                callbacks[#callbacks + 1] = callback
            end
        end
        function EU.TriggerOnVariablesLoaded()
            if triggered then return end
            triggered = true
            _G.secureexecuterange(callbacks, function(_, fn) fn() end)
        end
        function st.variablesLoaded()
            st.cvarsLoaded = true
            if era then _G.UIParent.variablesLoaded = true end
            _G.EventUtil.TriggerOnVariablesLoaded()
        end
    end
    -- Calls callback once every listed event has fired (the game also asserts each event name is valid; not here).
    function EU.ContinueAfterAllEvents(callback, ...)
        -- A source-backed registry can replace the packaged one after installation.
        local registry = _G.EventRegistry or ER
        local seen, owner = {}, {}
        local events = { ... }
        local function done() for _, e in ipairs(events) do if not seen[e] then return false end end return true end
        for _, event in ipairs(events) do
            seen[event] = false
            registry:RegisterFrameEventAndCallback(event, function()
                seen[event] = true
                registry:UnregisterFrameEventAndCallback(event, owner)
                if done() then callback() end
            end, owner)
        end
    end
    defs.EventUtil = EU

    ---------------------------------------------------------------- Pools
    -- Blizzard_SharedXMLBase/Pools.lua. The secure variants add proxies and taint rules; offline they are the plain pool.
    local Pool = {}
    Pool.__index = Pool
    -- Acquire: a free object, or a new one that goes through the resetter once with new = true.
    function Pool:Acquire()
        if self.numActive == self.capacity then return nil, false end
        local obj = table.remove(self.inactive)
        local new = obj == nil
        if new then
            obj = self.createFunc(self)
            assert(type(obj) == "table")
            self.resetFunc(self, obj, new)
        end
        self.active[obj] = true
        self.numActive = self.numActive + 1
        return obj, new
    end
    function Pool:IsActive(obj) return self.active[obj] ~= nil end
    -- Releasing an object that is not active reports through the error handler and returns false.
    function Pool:Release(obj, canFailToFindObject)
        local active = self:IsActive(obj)
        if not canFailToFindObject and not active then
            soft(("Attempted to release inactive object '%s'"):format(tostring(obj)))
        end
        if active then
            self.resetFunc(self, obj)
            table.insert(self.inactive, obj)
            self.active[obj] = nil
            self.numActive = self.numActive - 1
        end
        return active
    end
    local each = env.bornNext or next
    function Pool:ReleaseAll() for obj in each, self.active do self:Release(obj) end end
    function Pool:EnumerateActive() return each, self.active end
    function Pool:EnumerateInactive() return ipairs(self.inactive) end
    function Pool:GetNumActive() return self.numActive end
    function Pool:GetNextActive(current) return next(self.active, current) end
    function Pool:GetTemplate() return self.template end
    local function newPool(createFunc, resetFunc, capacity)
        local p = setmetatable({ createFunc = createFunc, resetFunc = resetFunc or noop, active = {}, inactive = {}, numActive = 0,
            capacity = capacity or math.huge }, Pool)
        if p.capacity ~= math.huge then -- Reserve: make the objects now
            for _ = 1, p.capacity do p:Acquire() end
            p:ReleaseAll()
        end
        return p
    end
    defs.Pool_HideAndClearAnchors = function(pool, region) region:Hide(); region:ClearAllPoints() end
    defs.Pool_HideAndSetToDefaults = function(pool, region) region:SetToDefaults(); region:Hide() end
    local hideAndClear = defs.Pool_HideAndClearAnchors
    local function regionPool(template, create, resetFunc, capacity)
        local p = newPool(create, resetFunc or hideAndClear, capacity)
        p.template = template
        return p
    end
    local function framePool(frameType, parent, template, resetFunc, forbidden, postCreate, capacity)
        local function create()
            local make = forbidden and _G.CreateForbiddenFrame or _G.CreateFrame
            local f = make(frameType, nil, parent, template)
            if postCreate then postCreate(f) end
            return f
        end
        return regionPool(template, create, resetFunc, capacity)
    end
    local function texturePool(parent, layer, subLayer, template, resetFunc, capacity)
        return regionPool(template, function() return parent:CreateTexture(nil, layer, template, subLayer) end, resetFunc, capacity)
    end
    local function fontStringPool(parent, layer, subLayer, template, resetFunc, capacity)
        return regionPool(template, function() return parent:CreateFontString(nil, layer, template, subLayer) end, resetFunc, capacity)
    end
    local function maskPool(parent, layer, subLayer, template, resetFunc, capacity)
        return regionPool(template, function() return parent:CreateMaskTexture(nil, layer, template, subLayer) end, resetFunc, capacity)
    end
    -- A frame pool collection keeps one frame pool per template (and specialization): Acquire(template) takes from it.
    local Coll = {}
    Coll.__index = Coll
    local function collKey(template, specialization) return tostring(template) .. "|" .. tostring(specialization) end
    function Coll:GetOrCreatePool(frameType, parent, template, resetFunc, forbidden, specialization, capacity)
        local key = collKey(template, specialization)
        local p = self.pools[key]
        if not p then
            local post
            if type(specialization) == "function" then post = specialization
            elseif type(specialization) == "table" then post = function(f) mix(f, specialization) end end -- (unmeasured, chosen, gap W12: mixin only)
            p = framePool(frameType, parent, template, resetFunc, forbidden, post, capacity)
            self.pools[key] = p; self.order[#self.order + 1] = p
        end
        return p
    end
    function Coll:GetPool(template, specialization) return self.pools[collKey(template, specialization)] end
    function Coll:Acquire(template, specialization)
        local p = assert(self:GetPool(template, specialization), "no pool for this template")
        return p:Acquire()
    end
    function Coll:Release(obj)
        for _, p in ipairs(self.order) do if p:IsActive(obj) then return p:Release(obj) end end
        soft(("Attempted to release object '%s' that doesn't belong to this pool"):format(tostring(obj)))
        return false
    end
    function Coll:ReleaseAll() for _, p in ipairs(self.order) do p:ReleaseAll() end end
    function Coll:GetNumActive() local n = 0 for _, p in ipairs(self.order) do n = n + p:GetNumActive() end return n end
    function Coll:EnumerateActive()
        local list = {}
        for _, p in ipairs(self.order) do for obj in p:EnumerateActive() do list[#list + 1] = obj end end
        local i = 0
        return function() i = i + 1; if list[i] then return list[i], true end end
    end
    local function newColl() return setmetatable({ pools = {}, order = {} }, Coll) end
    defs.CreateObjectPool = newPool
    defs.CreateSecureObjectPool = newPool
    defs.CreateUnsecuredObjectPool = newPool
    defs.CreateFramePool = framePool
    defs.CreateSecureFramePool = framePool
    defs.CreateTexturePool, defs.CreateSecureTexturePool = texturePool, texturePool
    defs.CreateFontStringPool, defs.CreateSecureFontStringPool = fontStringPool, fontStringPool
    defs.CreateMaskTexturePool, defs.CreateSecureMaskTexturePool = maskPool, maskPool
    defs.CreateUnsecuredTexturePool = texturePool
    defs.CreateUnsecuredFontStringPool = fontStringPool
    defs.CreateUnsecuredMaskTexturePool = maskPool
    -- Unsecured frame pool: (frameType, parent, template, resetFunc, capacity), no forbidden flag.
    defs.CreateUnsecuredFramePool = function(frameType, parent, template, resetFunc, capacity)
        return framePool(frameType, parent, template, resetFunc, false, nil, capacity)
    end
    defs.CreateUnsecuredRegionPoolInstance = regionPool
    defs.CreateFramePoolCollection, defs.CreateSecureFramePoolCollection, defs.CreateUnsecuredFramePoolCollection = newColl, newColl, newColl

    ---------------------------------------------------------------- Vector2D
    -- Blizzard_SharedXML/Vector2D.lua. Cross keeps the source's quirk: it stores the scalar in x and clears y.
    local V = {}
    local function V_cross(lx, ly, rx, ry) return lx * ry - ly * rx end
    function V:OnLoad(x, y) self:SetXY(x, y) end
    function V:IsEqualTo(o) return self.x == o.x and self.y == o.y end
    function V:GetXY() return self.x, self.y end
    function V:SetXY(x, y) self.x = x; self.y = y end
    function V:ScaleBy(s) self:SetXY(self.x * s, self.y * s) return self end
    function V:DivideBy(s) self:SetXY(self.x / s, self.y / s) return self end
    function V:Add(o) self:SetXY(self.x + o.x, self.y + o.y) return self end
    function V:Subtract(o) self:SetXY(self.x - o.x, self.y - o.y) return self end
    function V:Cross(o) self:SetXY(V_cross(self.x, self.y, o:GetXY())) return self end
    function V:Dot(o) return self.x * o.x + self.y * o.y end
    function V:IsZero() return self.x == 0 and self.y == 0 end
    function V:GetLengthSquared() return self.x * self.x + self.y * self.y end
    function V:GetLength() return sqrt(self:GetLengthSquared()) end
    function V:Normalize() local l = self:GetLength() self:SetXY(self.x / l, self.y / l) return self end
    function V:Clone() return defs.CreateVector2D(self:GetXY()) end
    defs.Vector2DMixin = V
    defs.CreateVector2D = function(x, y) local v = fromMixins(V); v:OnLoad(x, y); return v end
    defs.Vector2D_Add = function(lx, ly, rx, ry) return lx + rx, ly + ry end
    defs.Vector2D_Subtract = function(lx, ly, rx, ry) return lx - rx, ly - ry end
    defs.Vector2D_ScaleBy = function(s, x, y) return x * s, y * s end
    defs.Vector2D_DivideBy = function(d, x, y) return x / d, y / d end
    defs.Vector2D_Dot = function(lx, ly, rx, ry) return lx * rx + ly * ry end
    defs.Vector2D_Cross = V_cross
    defs.Vector2D_GetLength = function(x, y) return sqrt(x * x + y * y) end

    if env.level9 then
        -- SharedXMLBase/MathUtil.lua and MapCanvas. Angles are radians except ClampDegrees.
        function defs.ClampMod(x, m)
            if era then return (x % m + m) % m end
            return math.wrap(x, 0, m)
        end
        function defs.ClampDegrees(x) return defs.ClampMod(x, 360) end
        function defs.Sign(x) return x > 0 and 1 or (x == 0 and 0 or -1) end
        function defs.NegateIf(x, flag) return flag and -x or x end
        function defs.Square(x) return x * x end
        function defs.RoundToNearestMultiple(x, step) return _G.Round(x / step) * step end
        function defs.RandomFloatInRange(lo, hi) return _G.Lerp(lo, hi, math.random()) end
        function defs.WithinRange(x, lo, hi) return lo <= x and x <= hi end
        function defs.WithinRangeExclusive(x, lo, hi) return lo < x and x < hi end
        function defs.CalculateDistanceSq(x, y, u, v)
            local dx, dy = u - x, v - y
            return dx * dx + dy * dy
        end
        defs.SquaredDistanceBetweenPoints = defs.CalculateDistanceSq
        function defs.CalculateDistance(...) return sqrt(defs.CalculateDistanceSq(...)) end
        function defs.CalculateAngleBetween(x, y, u, v) return math.atan2(v - y, u - x) end
        function defs.CreateCounter(initial, step)
            local n, delta = initial or 0, step or 1
            local function advance() n = n + delta; return n end
            return function() return _G.securecallfunction(advance) end
        end
        local A = {}
        function A:Init(n) self.count = n or 0 end
        A.Reset = A.Init
        function A:Add(n) self.count = self.count + n; return self.count end
        function A:Subtract(n) self.count = self.count - n; return self.count end
        function A:Count() return self.count end
        defs.AccumulatorMixin = A
        function defs.CreateAccumulator(n) local a = fromMixins(A); a:Init(n); return a end

        function defs.AreVector2DEqual(a, b)
            if a and b then return a:IsEqualTo(b) end
            return a == b
        end
        function defs.Vector2D_GetLengthSquared(x, y) return x*x + y*y end
        function defs.Vector2D_Normalize(x, y) return defs.Vector2D_DivideBy(defs.Vector2D_GetLength(x, y), x, y) end
        function defs.Vector2D_CalculateAngleBetween(...) return math.atan2(V_cross(...), defs.Vector2D_Dot(...)) end
        function defs.Vector2D_RotateDirection(angle, x, y)
            local c, s = math.cos(angle), math.sin(angle)
            return c*x - s*y, s*x + c*y
        end
        function V:RotateDirection(angle)
            self:SetXY(defs.Vector2D_RotateDirection(angle, self:GetXY()))
            return self
        end
    end

    if env.level9 then
        -- SharedXML/RegionUtil.lua. Local coordinates use the scaled rectangle.
        local R = {}
        function R.IsDescendantOf(child, parent)
            if not child or not parent then return false end
            local p = child:GetParent()
            while p do
                if p == parent then return true end
                p = p:GetParent()
            end
            return false
        end
        function R.IsDescendantOfOrSame(child, parent)
            return (child and child == parent) or R.IsDescendantOf(child, parent)
        end
        function R.IsAnyDescendantOfOrSame(children, parent)
            for _, child in ipairs(children) do if R.IsDescendantOfOrSame(child, parent) then return true end end
            return false
        end
        function R.CalculateDistanceSqBetween(a, b)
            local x, y = a:GetCenter()
            local u, v = b:GetCenter()
            return x and u and defs.CalculateDistanceSq(x, y, u, v) or 0
        end
        function R.CalculateDistanceBetween(a, b) return sqrt(R.CalculateDistanceSqBetween(a, b)) end
        function R.CalculateAngleBetween(a, b)
            local x, y = a:GetCenter()
            return defs.CalculateAngleBetween(x, y, b:GetCenter())
        end
        function R.GetSides(r)
            local l, b, w, h = r:GetRect()
            return l, l and l + w, b, b and b + h
        end
        function R.GetBounds(r) return r:GetLeft(), r:GetRight(), r:GetTop(), (r:GetBottom()) end
        function R.GetRegionPoint(r, x, y, invert)
            local l, b, _, h = r:GetScaledRect()
            if not l then return end
            local scale = r:GetEffectiveScale()
            return (x - l) / scale, (invert and b + h - y or y - b) / scale
        end
        function R.GetRegionPointFromCursor(r, invert)
            local x, y = _G.GetCursorPosition()
            return R.GetRegionPoint(r, x, y, invert)
        end
        function R.GetPointsArray(r)
            local points = {}
            for i = 1, r:GetNumPoints() do points[i] = _G.AnchorUtil.CreateAnchorFromPoint(r, i) end
            return points
        end
        function R.ApplyRegionPoints(r, points)
            if not points or #points == 0 then return end
            r:ClearAllPoints()
            for _, anchor in ipairs(points) do anchor:SetPoint(r) end
        end
        if not era then
            local function key(r)
                local l, b, _, h = r:GetRect()
                if l and h then return (b + h) * 20000 - l end
                return -math.huge
            end
            function R.SortByTopLeft(regions)
                local keys = {}
                for _, r in ipairs(regions) do keys[r] = key(r) end
                table.sort(regions, function(a, b) return keys[a] > keys[b] end)
                return regions
            end
            function R.GetTopLeftMost(regions)
                local first, best = regions[1], -math.huge
                for _, r in ipairs(regions) do
                    local k = key(r)
                    if k > best then first, best = r, k end
                end
                return first
            end
        end
        for name, fn in pairs(R) do defs["RegionUtil." .. name] = fn end
    end

    if env.level9 then
        -- SharedXML Vector3D. Methods mutate, the named vector helpers return a copy.
        local V = {}
        defs.Vector3DMixin = V
        function V:SetXYZ(x, y, z) self.x, self.y, self.z = x, y, z end
        function V:OnLoad(...) self:SetXYZ(...) end
        function V:GetXYZ() return self.x, self.y, self.z end
        function V:IsEqualTo(v) return self.x == v.x and self.y == v.y and self.z == v.z end
        function defs.CreateVector3D(...)
            local v = fromMixins(V)
            v:OnLoad(...)
            return v
        end
        function V:Clone() return defs.CreateVector3D(self:GetXYZ()) end
        function defs.AreVector3DEqual(a, b)
            if a and b then return a:IsEqualTo(b) end
            return a == b
        end
        function defs.Vector3D_Add(x,y,z,i,j,k) return x+i, y+j, z+k end
        function defs.Vector3D_Subtract(x,y,z,i,j,k) return x-i, y-j, z-k end
        function defs.Vector3D_Cross(x,y,z,i,j,k) return y*k-z*j, z*i-x*k, x*j-y*i end
        function defs.Vector3D_Dot(x,y,z,i,j,k) return x*i + y*j + z*k end
        function defs.Vector3D_ScaleBy(s,x,y,z) return x*s, y*s, z*s end
        function defs.Vector3D_DivideBy(s,x,y,z) return x/s, y/s, z/s end
        function defs.Vector3D_GetLengthSquared(x,y,z) return x*x + y*y + z*z end
        function defs.Vector3D_GetLength(...) return sqrt(defs.Vector3D_GetLengthSquared(...)) end
        function defs.Vector3D_Normalize(...) return defs.Vector3D_DivideBy(defs.Vector3D_GetLength(...), ...) end
        for _, name in ipairs({"Add", "Subtract", "Cross"}) do
            local op = defs["Vector3D_" .. name]
            V[name] = function(self, other)
                self:SetXYZ(op(self.x, self.y, self.z, other:GetXYZ()))
                return self
            end
        end
        function V:Dot(v) return defs.Vector3D_Dot(self.x, self.y, self.z, v:GetXYZ()) end
        function V:ScaleBy(s) self:SetXYZ(defs.Vector3D_ScaleBy(s, self:GetXYZ())); return self end
        function V:DivideBy(s) self:SetXYZ(defs.Vector3D_DivideBy(s, self:GetXYZ())); return self end
        function V:Normalize() self:SetXYZ(defs.Vector3D_Normalize(self:GetXYZ())); return self end
        function V:GetLength() return defs.Vector3D_GetLength(self:GetXYZ()) end
        function V:GetLengthSquared() return defs.Vector3D_GetLengthSquared(self:GetXYZ()) end
        function defs.Vector3D_AddVector(a,b) return a:Clone():Add(b) end
        function defs.Vector3D_SubtractVector(a,b) return a:Clone():Subtract(b) end
        function defs.Vector3D_NormalizeVector(v) return v:Clone():Normalize() end
        function defs.Vector3D_ScaleVector(s,v) return v:Clone():ScaleBy(s) end
        function defs.Vector3D_CalculateNormalFromYawPitch(y,p)
            return math.cos(p)*math.cos(y), math.cos(p)*math.sin(y), -math.sin(p)
        end
        function defs.Vector3D_CalculateYawPitchFromNormal(x,y,z)
            return (x == 0 and y == 0) and 0 or math.atan2(y,x), math.asin(-z)
        end
        function defs.Vector3D_CalculateYawPitchFromNormalVector(v)
            return defs.Vector3D_CalculateYawPitchFromNormal(v:GetXYZ())
        end
        function defs.Vector3D_CreateNormalVectorFromYawPitch(...)
            return defs.CreateVector3D(defs.Vector3D_CalculateNormalFromYawPitch(...))
        end

        -- UIParent (Era) and TextureUtil (Forever) advance on the tick after crossing the threshold.
        local function animate(t, w, h, fw, fh, count, elapsed, interval)
            if not t.frame then
                t.frame, t.throttle = 1, interval
                t.numColumns, t.numRows = floor(w/fw), floor(h/fh)
                t.columnWidth, t.rowHeight = fw/w, fh/h
            end
            if t.throttle <= interval then t.throttle = t.throttle + elapsed; return end
            local index = (t.frame - 1 + floor(t.throttle / interval)) % count
            t.throttle = 0
            local left, bottom = index % t.numColumns * t.columnWidth, ceil((index + 1) / t.numColumns) * t.rowHeight
            t:SetTexCoord(left, left + t.columnWidth, bottom - t.rowHeight, bottom)
            t.frame = index + 1
        end
        defs.AnimateTexCoords, defs["TextureUtil.AnimateTexCoords"] = animate, animate
        function defs.DeltaLerp(a, b, amount, seconds)
            return a + (b - a) * math.min(math.max(amount * seconds * 60, 0), 1)
        end
        function defs.RoundToSignificantDigits(value, digits)
            if not era then return math.round(value, digits) end
            local scale = 10 ^ digits
            return _G.Round(value * scale) / scale
        end
        function defs.CreateColorFromRGBAHexString(hex)
            if #hex == 8 then return defs.CreateColorFromHexString(hex:sub(7) .. hex:sub(1,6)) end
            soft("CreateColorFromHexString input must be hexadecimal digits in this format: RRGGBBAA")
        end
        function defs.CreateColorFromRGBHexString(hex)
            if #hex == 6 then return defs.CreateColorFromHexString("FF" .. hex) end
            soft("CreateColorFromHexString input must be hexadecimal digits in this format: RRGGBB")
        end
    end

    ---------------------------------------------------------------- LinkUtil
    -- Blizzard_SharedXML/LinkUtil.lua.
    local handlers = {}
    defs["LinkUtil.RegisterLinkHandler"] = function(linkType, handler)
        if type(linkType) ~= "string" then soft(("attempted to register an invalid link type '%s'"):format(tostring(linkType))) return end
        if handlers[linkType] ~= nil then soft(("attempted to register a duplicate link handler for '%s'"):format(linkType)) return end
        handlers[linkType] = handler
    end
    defs["LinkUtil.IsLinkHandlerRegistered"] = function(linkType) return handlers[linkType] ~= nil end
    defs.LinkProcessorResponse = { Unhandled = 1, Handled = 2 }
    defs["LinkUtil.SplitLinkData"] = function(data)
        local linkType, options = split(":", data, 2)
        return linkType, options or ""
    end
    defs["LinkUtil.ProcessLink"] = function(link, text, contextData)
        local linkType, options = defs["LinkUtil.SplitLinkData"](link)
        local fn = handlers[linkType]
        if not fn then return defs.LinkProcessorResponse.Unhandled end
        local response = fn(link, text, { type = linkType, options = options }, contextData)
        if response == nil then response = defs.LinkProcessorResponse.Handled end
        return response
    end
    defs["LinkUtil.FormatLink"] = function(linkType, text, ...)
        local link = table.concat({ ("|H%s"):format(linkType), ... }, ":")
        if text then return link .. ("|h%s|h"):format(text) end
        return link .. "|h"
    end
    defs["LinkUtil.SplitLink"] = function(link) return link:match("^|H(.+)|h(.*)|h$") end
    defs["LinkUtil.SplitLinkOptions"] = function(options) return split(":", options) end
    -- First link in the text: linkType, linkOptions, displayText.
    defs["LinkUtil.ExtractLink"] = function(text) return text:match("|H([^:]*):([^|]*)|h(.*)|h") end
    defs["LinkUtil.IsLinkType"] = function(link, matchType) return (defs["LinkUtil.ExtractLink"](link)) == matchType end

    ---------------------------------------------------------------- DataProvider and scroll view
    -- Blizzard_SharedXML/DataProvider.lua: a list that triggers OnInsert, OnRemove, OnSizeChanged, OnSort and OnMove.
    local DP = fromMixins(CBR)
    DP:GenerateCallbackEvents({ "OnSizeChanged", "OnInsert", "OnRemove", "OnSort", "OnMove" })
    local EV = DP.Event
    function DP:Init(tbl)
        CBR.OnLoad(self)
        self.collection = {}
        if tbl then self:InsertTable(tbl) end
    end
    function DP:IsVirtual() return false end
    function DP:Enumerate(a, b) return defs.CreateTableEnumerator(self.collection, a, b) end
    function DP:ReverseEnumerate()
        local c = self.collection
        return function(_, i) i = i - 1; if c[i] ~= nil then return i, c[i] end end, c, #c + 1
    end
    function DP:GetCollection() return self.collection end
    function DP:GetSize() return #self.collection end
    function DP:IsEmpty() return #self.collection == 0 end
    function DP:HasSortComparator() return self.sortComparator ~= nil end
    local function insertInternal(self, data, index)
        if index == nil then
            table.insert(self.collection, data); index = #self.collection
        else
            table.insert(self.collection, index, data)
        end
        self:TriggerEvent(EV.OnInsert, index, data, self:HasSortComparator())
    end
    if env.level9 then
        -- SharedXML DataProvider and TableUtil. Preserve the iterator triple.
        defs.CreateTableReverseEnumerator = function(rows, first, last)
            first = first or 1
            return function(t, i)
                i = i - 1
                if i >= first and t[i] ~= nil then return i, t[i] end
            end, rows, (last or #rows) + 1
        end
        DP.InsertInternal = insertInternal
        function DP:ReverseEnumerate(a, b) return defs.CreateTableReverseEnumerator(self.collection, a, b) end
        function DP:EnumerateEntireRange() return self:Enumerate() end
        function DP:ReverseEnumerateEntireRange() return self:ReverseEnumerate() end
        function DP:MoveElementDataToIndex(data, index)
            local from = self:FindIndex(data)
            if not from then error("MoveElementDataToIndex requires elementData to exist.") end
            if from == index then return end
            self:RemoveIndex(from)
            self:InsertAtIndex(data, index)
            self:TriggerEvent(EV.OnMove, data, from, index)
        end
        function DP:ReplaceAtIndex(index, data)
            self:RemoveIndex(index)
            self:InsertAtIndex(data, index)
        end
        function DP:RemoveAllByPredicate(predicate)
            for i = self:GetSize(), 1, -1 do
                if predicate(self:Find(i)) then self:RemoveIndex(i) end
            end
        end
        function DP:RemoveByPredicate(predicate)
            local _, data = self:FindByPredicate(predicate)
            if data then self:Remove(data) end
        end
    end
    function DP:Sort(comparator)
        local c = self.sortComparator or comparator
        if c then table.sort(self.collection, c); self:TriggerEvent(EV.OnSort) end
    end
    function DP:InsertAtIndex(data, index)
        insertInternal(self, data, index)
        self:TriggerEvent(EV.OnSizeChanged, self:HasSortComparator())
        self:Sort()
    end
    function DP:Insert(...)
        local n = select("#", ...)
        for i = 1, n do insertInternal(self, (select(i, ...))) end
        if n > 0 then self:TriggerEvent(EV.OnSizeChanged, self:HasSortComparator()) end
        self:Sort()
    end
    function DP:InsertTableRange(tbl, from, to)
        if to - from < 0 then return end
        for i = from, to do insertInternal(self, tbl[i]) end
        self:TriggerEvent(EV.OnSizeChanged, self:HasSortComparator())
        self:Sort()
    end
    function DP:InsertTable(tbl) self:InsertTableRange(tbl, 1, #tbl) end
    function DP:RemoveIndexRange(from, to)
        local before = #self.collection
        from = math.max(1, from); to = math.min(before, to)
        while to >= from do
            local data = self.collection[to]
            table.remove(self.collection, to)
            self:TriggerEvent(EV.OnRemove, data, to)
            to = to - 1
        end
        if #self.collection ~= before then self:TriggerEvent(EV.OnSizeChanged, false) end
    end
    function DP:RemoveIndex(i) self:RemoveIndexRange(i, i) end
    -- Removes each value (last argument first); returns the index of the last one removed.
    function DP:Remove(...)
        local removed, before = nil, #self.collection
        for i = select("#", ...), 1, -1 do
            local data = select(i, ...)
            local index = tIndexOf(self.collection, data)
            if index then
                table.remove(self.collection, index)
                self:TriggerEvent(EV.OnRemove, data, index)
                removed = index
            end
        end
        if #self.collection ~= before then self:TriggerEvent(EV.OnSizeChanged, false) end
        return removed
    end
    function DP:SetSortComparator(comparator, skipSort)
        self.sortComparator = comparator
        if not skipSort then self:Sort() end
    end
    function DP:ClearSortComparator() self.sortComparator = nil end
    function DP:Find(index) return self.collection[index] end
    function DP:FindLast() return self.collection[#self.collection] end
    function DP:FindIndex(data)
        for i, v in ipairs(self.collection) do if v == data then return i, v end end
    end
    function DP:FindByPredicate(pred)
        for i, v in ipairs(self.collection) do if pred(v) then return i, v end end
    end
    function DP:FindElementDataByPredicate(pred) local _, v = self:FindByPredicate(pred) return v end
    function DP:FindIndexByPredicate(pred) local i = self:FindByPredicate(pred) return i end
    function DP:ContainsByPredicate(pred) return self:FindByPredicate(pred) ~= nil end
    function DP:ForEach(fn) for _, v in ipairs(self.collection) do fn(v) end end
    function DP:ReverseForEach(fn) for _, v in self:ReverseEnumerate() do fn(v) end end
    function DP:Flush()
        local old = self.collection
        self.collection = {}
        for i, v in ipairs(old) do self:TriggerEvent(EV.OnRemove, v, i) end
        self:TriggerEvent(EV.OnSizeChanged, false)
    end
    defs.DataProviderMixin = DP
    defs.CreateDataProvider = function(tbl) local p = fromMixins(DP); p:Init(tbl); return p end

    if env.level9 then
        -- SharedXML IndexRangeDataProvider: enumerate numbers without allocating one row per index.
        local Range = fromMixins(CBR)
        Range:GenerateCallbackEvents({"OnSizeChanged"})
        function Range:Init(size) CBR.OnLoad(self); self:SetSize(size) end
        function Range:IsVirtual() return true end
        function Range:GetSize() return self.size end
        function Range:SetSize(size)
            self.size = math.max(0, size)
            self:TriggerEvent(self.Event.OnSizeChanged, false)
        end
        function Range:Flush() self:SetSize(0) end
        function Range:Enumerate(first, last)
            local limit = last or self.size
            return function(_, i)
                if i < limit then return i + 1, i + 1 end
            end, nil, (first or 1) - 1
        end
        function Range:EnumerateEntireRange() return self:Enumerate() end
        function Range:Find(i) if i <= self.size then return i end end
        function Range:FindByPredicate(fn)
            for i = 1, self.size do if fn(i) then return i end end
        end
        function Range:ContainsByPredicate(fn) return self:FindByPredicate(fn) ~= nil end
        defs.IndexRangeDataProviderMixin = Range
        function defs.CreateIndexRangeDataProvider(size)
            local p = fromMixins(Range)
            p:Init(size or 0)
            return p
        end

        -- SharedXML TreeListDataProvider: root is synthetic. Only visible rows use the cached list.
        local Tree, Node = fromMixins(CBR), {}
        Tree:GenerateCallbackEvents({"OnSizeChanged", "OnRemove", "OnSort", "OnMove"})
        defs.TreeDataProviderConstants = {
            Collapsed = true, Uncollapsed = false, SetChildCollapse = true, RetainChildCollapse = false,
            SkipInvalidation = true, DoInvalidation = false, ExcludeCollapsed = true, IncludeCollapsed = false,
        }
        function Node:Init(provider, parent, data)
            self.dataProvider, self.parent, self.data, self.nodes = provider, parent, data, {}
        end
        local function newNode(...)
            local n = fromMixins(Node)
            n:Init(...)
            return n
        end
        function Node:GetNodes() return self.nodes end
        function Node:GetParent() return self.parent end
        function Node:GetDepth() return self.parent and self.parent:GetDepth() + 1 or 0 end
        function Node:GetData() return self.data end
        function Node:GetSize() return #self.nodes end
        function Node:GetFirstNode() return self.nodes[1] end
        function Node:Invalidate() self.dataProvider:Invalidate() end
        function Node:Flush() self.nodes = {}; self:Invalidate() end
        function Node:Insert(data) return self:InsertNodeAtIndex(data) end
        function Node:InsertNodeAtIndex(data, index)
            return self:InsertNode(newNode(self.dataProvider, self, data), index)
        end
        function Node:InsertNode(node, index)
            table.insert(self.nodes, index or #self.nodes + 1, node)
            self:Invalidate()
            self:Sort()
            return node
        end
        function Node:Remove(node, skip)
            local i = tIndexOf(self.nodes, node)
            if i then
                table.remove(self.nodes, i)
                if not skip then self:Invalidate() end
                return node
            end
        end
        function Node:MoveNode(node)
            local old = node.parent
            self.dataProvider:Remove(node)
            node.parent = self
            self:InsertNode(node)
            self.dataProvider:TriggerEvent("OnMove", node, old, self)
            return node
        end
        function Node:MoveNodeRelativeTo(node, ref, offset)
            if not tIndexOf(self.nodes, ref) then error("MoveNodeRelativeToNode requires reference node to exist.") end
            if self:HasSortComparator() then error("MoveNodeRelativeToNode cannot move a node into a sorted node.") end
            local old = node.parent
            self.dataProvider:Remove(node)
            node.parent = self
            table.insert(self.nodes, tIndexOf(self.nodes, ref) + offset, node)
            self:Invalidate()
            self.dataProvider:TriggerEvent("OnMove", node, old, self)
            return node
        end
        function Node:HasSortComparator() return self.sortComparator ~= nil end
        function Node:SetSortComparator(fn, recursive, skip)
            self.sortComparator = fn
            if recursive then
                for _, child in ipairs(self.nodes) do child:SetSortComparator(fn, true, skip) end
            end
            if not skip then self:Sort() end
        end
        function Node:Sort()
            if self.sortComparator then
                table.sort(self.nodes, self.sortComparator)
                self.dataProvider:TriggerEvent("OnSort")
            end
        end
        function Node:SetChildrenCollapsed(...)
            for _, child in ipairs(self.nodes) do child:SetCollapsed(...) end
        end
        function Node:SetCollapsed(value, recursive, skip)
            self.collapsed = value
            if recursive then self:SetChildrenCollapsed(value, true, true) end
            if not skip then self:Invalidate() end
        end
        function Node:IsCollapsed() return self.collapsed end
        function Node:ToggleCollapsed(...)
            local value = not self.collapsed
            self:SetCollapsed(value, ...)
            return value
        end
        if not era then
            function Node:SetParentsCollapsed(value, skip)
                local n = self
                while n do n:SetCollapsed(value, false, skip); n = n.parent end
            end
            function Node:SetBranchCollapsed(value, recursive, skip)
                self:SetCollapsed(value, recursive, skip)
                self:SetParentsCollapsed(value, skip)
            end
        end

        local function walk(root, visible)
            local stack, index = {}, 0
            local function push(n)
                for i = #n.nodes, 1, -1 do stack[#stack + 1] = n.nodes[i] end
            end
            push(root)
            return function()
                local n = table.remove(stack)
                if n then
                    if not visible or not n.collapsed then push(n) end
                    index = index + 1
                    return index, n
                end
            end
        end
        function Tree:Init() CBR.OnLoad(self); self.node = newNode(self) end
        function Tree:IsVirtual() return false end
        function Tree:GetRootNode() return self.node end
        function Tree:GetChildrenNodes() return self.node.nodes end
        function Tree:GetFirstChildNode() return self.node.nodes[1] end
        function Tree:Invalidate() self:TriggerEvent("OnSizeChanged", false) end
        function Tree:IsEmpty() return self:GetSize(false) == 0 end
        function Tree:Insert(data) return self.node:Insert(data) end
        function Tree:InsertAtIndex(data, i) return self.node:InsertNodeAtIndex(data, i) end
        function Tree:Remove(n) if n then n.parent:Remove(n) end end
        function Tree:SetSortComparator(...) self.node:SetSortComparator(...) end
        function Tree:HasSortComparator() return self.node:HasSortComparator() end
        function Tree:Sort() self.node:Sort() end
        function Tree:EnumerateEntireRange() return self:Enumerate(nil, nil, false) end
        function Tree:Enumerate(first, last, visible)
            assert(visible ~= nil, "Parameter 'excludeCollapsed' is required.")
            local step, i = walk(self.node, visible), (first or 1) - 1
            for _ = 1, i do step() end
            -- In the non-linearized path the client checks the previous index before advancing.
            return function()
                if not last or i <= last then i = i + 1; return step() end
            end
        end
        function Tree:GetSize(visible)
            local size = 0
            for i in self:Enumerate(nil, nil, visible) do size = i end
            return size
        end
        function Tree:ForEach(fn, visible)
            for _, n in self:Enumerate(nil, nil, visible) do fn(n) end
        end
        function Tree:Find(i, visible)
            for j, n in self:Enumerate(nil, nil, visible) do if j == i then return n end end
        end
        function Tree:FindIndex(node, visible)
            return self:FindByPredicate(function(n) return n == node end, visible)
        end
        function Tree:FindByPredicate(fn, visible)
            for i, n in self:Enumerate(nil, nil, visible) do if fn(n) then return i, n end end
        end
        function Tree:FindElementDataByPredicate(...)
            local _, n = self:FindByPredicate(...)
            return n
        end
        function Tree:FindIndexByPredicate(...) return (self:FindByPredicate(...)) end
        function Tree:ContainsByPredicate(...) return self:FindByPredicate(...) ~= nil end
        function Tree:SetCollapsedByPredicate(value, fn)
            local n = self:FindElementDataByPredicate(fn, false)
            if n then n:SetCollapsed(value) end
        end
        function Tree:InsertInParentByPredicate(data, fn)
            local n = self:FindElementDataByPredicate(fn, false)
            if n then n:Insert(data) end
        end
        function Tree:Flush()
            local old = self.node
            self.node = newNode(self)
            for i, n in walk(old) do self:TriggerEvent("OnRemove", n, i) end
            self:TriggerEvent("OnSizeChanged", false)
        end
        function Tree:SetAllCollapsed(value)
            self.node:SetChildrenCollapsed(value, true, true)
            self:Invalidate()
        end
        function Tree:CollapseAll() self:SetAllCollapsed(true) end
        function Tree:UncollapseAll() self:SetAllCollapsed(false) end

        local Linear = fromMixins(Tree)
        function Linear:Invalidate() self.linearized = nil; Tree.Invalidate(self) end
        function Linear:Flush() self.linearized = nil; Tree.Flush(self) end
        function Linear:GetLinearized()
            if not self.linearized then
                local rows = {}
                for i, n in walk(self.node, true) do rows[i] = n end
                self.linearized = rows
            end
            return self.linearized
        end
        function Linear:GetSize(visible)
            if visible then return #self:GetLinearized() end
            return Tree.GetSize(self, visible)
        end
        function Linear:Enumerate(first, last, visible)
            if visible then return defs.CreateTableEnumerator(self:GetLinearized(), first, last) end
            return Tree.Enumerate(self, first, last, visible)
        end
        defs.TreeDataProviderMixin, defs.LinearizedTreeDataProviderMixin = Tree, Linear
        function defs.CreateTreeDataProvider()
            local p = fromMixins(Linear)
            p:Init()
            return p
        end
    end

    -- Blizzard_SharedXML/Shared/Scroll/ScrollBoxLinearView.lua: the view keeps what an addon sets and lays out row frames (#377).
    local View = {}
    function View:SetPadding(top, bottom, left, right, spacing)
        if env.level9 and _G.CreateScrollBoxPadding then
            self.padding = _G.CreateScrollBoxPadding(top, bottom, left, right, spacing)
            if self.padding then return end
        end
        self.padding = { top = top, bottom = bottom, left = left, right = right, spacing = spacing }
    end
    function View:GetPadding() return self.padding end
    function View:SetElementExtent(extent) self.elementExtent = extent end
    function View:GetElementExtent()
        if self.elementExtent~=nil then return self.elementExtent end
        if env.level9 and self.frames and self.frames[1] then
            local f=self.frames[1]
            return self.isHorizontal and f:GetWidth() or f:GetHeight()
        end
    end
    function View:SetElementExtentCalculator(fn) self.elementExtentCalculator = fn end
    function View:SetElementInitializer(template, initializer) self.template, self.initializer = template, initializer end
    function View:SetElementFactory(fn) self.elementFactory = fn end
    function View:SetElementResetter(fn) self.elementResetter = fn end
    function View:SetFrameFactoryResetter(fn) self.frameFactoryResetter = fn end
    function View:SetDataProvider(dp) self.dataProvider = dp end
    function View:GetDataProvider() return self.dataProvider end
    if env.level9 then
        function View:ReverseEnumerateDataProviderEntireRange()
            return self:GetDataProvider():ReverseEnumerate()
        end
    end
    function View:GetFrames() return self.frames or {} end
    function View:ForEachFrame(fn)
        if type(fn) ~= "function" then return end
        local list, map = self.frames or {}, self.dataByFrame or {}
        for _, f in ipairs(list) do fn(f, map[f]) end
    end
    function View:ReverseForEachFrame(fn)
        if type(fn) ~= "function" then return end
        local list, map = self.frames or {}, self.dataByFrame or {}
        for i = #list, 1, -1 do fn(list[i], map[list[i]]) end
    end
    function View:FlushFrames()
        local list, map = self.frames or {}, self.dataByFrame or {}
        -- The order of ScrollBoxListViewMixin:Flush and Release. The frame pool calls its resetter with (pool, frame).
        for i = #list, 1, -1 do
            local f = list[i]
            if type(self.elementResetter) == "function" then self.elementResetter(f, map[f]) end
            if self.layoutOwner then self.layoutOwner:TriggerEvent("OnReleasedFrame", f, map[f]) end
            list[i] = nil
            if type(self.frameFactoryResetter) == "function" then self.frameFactoryResetter(self.rowPool, f) end
            if type(f.Hide) == "function" then _G.securecallfunction(f.Hide, f) end
            f.GetElementData, f.GetOrderIndex = nil, nil
        end
        self.frames, self.frameByData, self.dataByFrame, self.indexByFrame = {}, {}, {}, {}
    end
    if env.level9 then
        function View:GetFactoryDataFromElementData(data)
            if not self.elementFactory then return self.template, self.initializer end
            local template, init
            self.elementFactory(function(t, fn) template, init = t, fn end, data)
            return template, init
        end
    end
    local function rowType(template)
        if env.level9 and type(template)=="string" then
            local info=_G.C_XMLUtil.GetTemplateInfo(template)
            if info and info.type then return info.type end
        end
        return "Frame"
    end
    function View:LayoutFrames(scrollBox)
        self:FlushFrames()
        if env.level9 and scrollBox and scrollBox.TriggerEvent then self.layoutOwner = scrollBox end
        local dp = self.dataProvider
        if type(dp) ~= "table" then return end
        -- Tree providers require an explicit excludeCollapsed for both calls.
        local tree = env.level9 and type(dp.GetRootNode) == "function"
        local size = type(dp.GetSize) == "function" and tonumber(tree and dp:GetSize(true) or dp:GetSize()) or 0
        if size <= 0 then return end
        local create = rawget(_G, "CreateFrame")
        if type(create) ~= "function" then return end
        local parent = (type(scrollBox) == "table" and scrollBox.ScrollTarget) or scrollBox
        local horiz = type(scrollBox) == "table" and type(scrollBox.IsHorizontal) == "function" and scrollBox:IsHorizontal()
        local limit = math.min(size, 200)
        local resetter = type(self.frameFactoryResetter) == "function" and self.frameFactoryResetter
        if resetter and not self.rowPool and _G.CreateFramePool then self.rowPool = _G.CreateFramePool("Frame", parent) end
        local function make(template)
            local row = create(rowType(template), nil, parent, template)
            if row and resetter then resetter(self.rowPool, row, true) end
            return row
        end
        local rows = {}
        for i = 1, limit do
            local elem
            if type(dp.Find) == "function" then
                if tree then elem = dp:Find(i, true) else elem = dp:Find(i) end
            end
            local frame, initializer
            if type(self.elementFactory) == "function" then
                self.elementFactory(function(template, init)
                    frame, initializer = make(template), init -- returns nothing, as Blizzard's factory
                end, elem)
                assert(frame, "ScrollBox: A frame was not returned from the element initializer or factory. Verify the factory object was called with a valid template.")
            else
                frame, initializer = make(self.template), self.initializer
            end
            if frame then
                local ext = self.elementExtent
                if type(self.elementExtentCalculator) == "function" then
                    ext = tonumber(self.elementExtentCalculator(i, elem)) or ext
                end
                if tonumber(ext) then
                    local size = horiz and frame.SetWidth or not horiz and frame.SetHeight
                    if type(size) == "function" then _G.securecallfunction(size, frame, tonumber(ext)) end
                end
                if rawget(frame, "GetElementData") == nil then rawset(frame, "GetElementData", function() return elem end) end
                if rawget(frame, "GetOrderIndex") == nil then rawset(frame, "GetOrderIndex", function() return i end) end
                self.frames[#self.frames + 1] = frame
                if elem ~= nil then self.frameByData[elem] = frame end
                self.dataByFrame[frame] = elem
                self.indexByFrame[frame] = i
                if type(frame.Show) == "function" then _G.securecallfunction(frame.Show, frame) end
                if self.layoutOwner then self.layoutOwner:TriggerEvent("OnAcquiredFrame", frame, elem, true) end
                rows[#rows + 1] = { frame, elem, type(initializer) == "function" and initializer }
            end
        end
        -- As in Blizzard's ScrollBoxListView.lua, the initializers run once every row is there, through secureexecuterange: an error
        -- goes to the error handler, and the other rows still run.
        _G.secureexecuterange(rows, function(_, row)
            if row[3] then row[3](row[1], row[2]) end
            if self.layoutOwner then self.layoutOwner:TriggerEvent("OnInitializedFrame", row[1], row[2]) end
        end)
        if self.layoutOwner then self.layoutOwner:TriggerEvent("OnDataRangeChanged", false) end
    end
    defs.CreateScrollBoxListLinearView = function(top, bottom, left, right, spacing)
        local v = fromMixins(CBR, View)
        v:OnLoad(); v:SetUndefinedEventsAllowed(true)
        v.templateInfos = {}
        if env.level9 then
            v.templateInfoCache = { GetTemplateInfos = function() return v.templateInfos end }
            -- The packaged layout owns its frames. Share public view state
            -- without replacing that layout or wiring provider callbacks twice.
            local mixin = _G.ScrollBoxListLinearViewMixin
            if mixin then
                for key in ("GetSpacing HasBiaxalLayout SetVirtualized IsVirtualized GetDataRange SetDataRange GetDataIndexBegin GetDataIndexEnd "
                    .."IsDataIndexWithinRange GetFrameLevelPolicy SetFrameLevelPolicy GetFrameLevelCounter "
                    .."GetDataProviderSize HasDataProvider FindElementData FindElementDataIndex "
                    .."SetElementStretchDisabled IsElementStretchDisabled GetFrameCount EnumerateFrames"):gmatch("%S+") do
                    v[key] = mixin[key]
                end
            end
        end
        v.frames, v.frameByData, v.dataByFrame, v.indexByFrame = {}, {}, {}, {}
        v:SetPadding(top, bottom, left, right, spacing)
        return v
    end
    defs["ScrollUtil.InitScrollBoxListWithScrollBar"] = function(scrollBox, scrollBar, view)
        scrollBox.view, scrollBox.scrollBar = view, scrollBar
    end

    ---------------------------------------------------------------- Font objects
    -- The Font widget (wiki "UIOBJECT Font"): CreateFont(name) answers a table with the getters and setters; nothing is loaded or drawn.
    local Font = {}
    Font.__index = Font
    local function fontString(self) return self.fontPath, self.fontSize, self.fontFlags end
    function Font:SetFont(path, size, flags) self.fontPath, self.fontSize, self.fontFlags = path, size, flags or "" return true end
    function Font:GetFont() return fontString(self) end
    function Font:SetFontHeight(height) self.fontSize = height end
    function Font:SetTextColor(r, g, b, a) self.textColor = { r, g, b, a or 1 } end
    function Font:GetTextColor() return unpack(self.textColor, 1, 4) end
    function Font:SetShadowColor(r, g, b, a) self.shadowColor = { r, g, b, a or 1 } end
    function Font:GetShadowColor() return unpack(self.shadowColor, 1, 4) end
    function Font:SetShadowOffset(x, y) self.shadowOffset, self.stockShadow = { x, y }, false end
    function Font:GetShadowOffset() return self.shadowOffset[1], self.shadowOffset[2] end
    function Font:SetJustifyH(v) self.justifyH = v end
    function Font:GetJustifyH() return self.justifyH end
    function Font:SetJustifyV(v) self.justifyV = v end
    function Font:GetJustifyV() return self.justifyV end
    function Font:SetSpacing(v) self.spacing = v end
    function Font:GetSpacing() return self.spacing end
    -- Font:SetIndentedWordWrap (wiki: UIOBJECT Font; FontableFrameMixin:SetIndentedWordWrap calls it on its font object)
    function Font:SetIndentedWordWrap(v) self.indentedWordWrap = v and true or false end
    function Font:GetIndentedWordWrap() return self.indentedWordWrap or false end
    function Font:GetName() return self.fontName end
    function Font:GetObjectType() return "Font" end
    function Font:IsObjectType(t) return t == "Font" or t == "FontInstance" or t == "Object" end
    -- Copies every property the other font answers for (an object or the name of a global font).
    function Font:CopyFontObject(other)
        if type(other) == "string" then other = _G[other] end
        if type(other) ~= "table" then return end
        local path, size, flags = call(other, "GetFont")
        if path then self:SetFont(path, size, flags) end
        local function take(getter, setter)
            local r = { call(other, getter) }
            if r[1] ~= nil then self[setter](self, unpack(r)) end
        end
        take("GetTextColor", "SetTextColor"); take("GetShadowColor", "SetShadowColor"); take("GetShadowOffset", "SetShadowOffset")
        take("GetJustifyH", "SetJustifyH"); take("GetJustifyV", "SetJustifyV"); take("GetSpacing", "SetSpacing")
        -- The shadow of most game fonts was not read, so a copy of one has an unknown shadow too (gap W7). The renderer reads this.
        local frames = env.st and env.st.frames
        local fonts, shadows = frames and frames.fonts, frames and frames.fontShadows
        local name = call(other, "GetName")
        self.stockShadow = rawget(other, "stockShadow")
        if self.stockShadow == nil then
            self.stockShadow = not (shadows and shadows[name or ""]) and (getmetatable(other) ~= Font or fonts and fonts[other.fontName or ""] ~= nil)
        end
    end
    function Font:SetAlpha(a) self.alpha = tonumber(a) or 1 end
    function Font:GetAlpha() return self.alpha or 1 end
    Font.SetFontObject = Font.CopyFontObject
    if env.level9 and env.st and env.st.frames then env.st.frames.copyFontObject = Font.CopyFontObject end
    -- A new font is Friz Quadrata 12, white, no shadow, centered (unmeasured, chosen, gap W7; the game's defaults come from the font file).
    defs.CreateFont = function(name)
        local f = setmetatable({ fontName = name, fontPath = "Fonts\\FRIZQT__.TTF", fontSize = 12, fontFlags = "",
            textColor = { 1, 1, 1, 1 }, shadowColor = { 0, 0, 0, 0 }, shadowOffset = { 0, 0 }, justifyH = "CENTER", justifyV = "MIDDLE",
            spacing = 0 }, Font)
        if name then _G[name] = f end
        return f
    end

    if env.level9 then
        -- TextSizeManager reads font names and resolves each one in _G.
        defs.GetFonts = function()
            local names = {}
            for name, f in pairs(_G) do
                if type(f) == "table" and getmetatable(f) == Font and rawget(f, "fontName") == name then
                    names[#names + 1] = name
                end
            end
            table.sort(names)
            return names
        end
    end

    -- Blizzard_CombatLog/Classic: player death links, aura filtering and unstyled full text.
    -- Vanilla/CombatLogColors sets the player's recap line to 0.70 gray.
    if env.level9 then
        defs.CombatLog_OnEvent = function(filter, timestamp, event, hideCaster, srcGUID, src, srcFlags, srcRaid, dstGUID, dst, dstFlags, dstRaid, ...)
            local opts = filter.settings
            local id, spell, school, value = ...
            if event == "UNIT_DIED" or event == "UNIT_DESTROYED" or event == "UNIT_DISSIPATES" then
                if dstGUID == _G.UnitGUID("player") then return _G.C_DeathRecap.GetRecapLink(id), 0.7, 0.7, 0.7 end
                spell, value = nil, nil
            elseif event:match("^SPELL_AURA_") then
                local kind = event == "SPELL_AURA_BROKEN_SPELL" and select(7, ...) or value
                if (kind == "BUFF" and opts.hideBuffs) or (kind == "DEBUFF" and opts.hideDebuffs) then return end
                if kind then event = event .. "_" .. kind end
                value = nil
            elseif event == "SWING_DAMAGE" then
                spell, value = nil, id
            elseif event ~= "SPELL_DAMAGE" and event ~= "SPELL_HEAL" and event ~= "RANGE_DAMAGE" then
                return
            end
            local key = "ACTION_" .. event
            if hideCaster then src = nil end
            if src and spell and rawget(_G, key .. "_POSSESSIVE") == "1" then src = _G.TEXT_MODE_A_STRING_POSSESSIVE:format(src) end
            local pattern = opts.fullText and (not src and rawget(_G, key .. "_FULL_TEXT_NO_SOURCE") or rawget(_G, key .. "_FULL_TEXT"))
            local parts = { src or "", spell or "", rawget(_G, key) or event, dst or "", value or "", [9] = value or "" }
            local line = (pattern or "%1$s %2$s %3$s %4$s %5$s."):gsub("%%(%d+)%$s", function(n) return parts[tonumber(n)] or "" end)
            line = line:gsub(" +", " "):gsub(" ([.,])", "%1"):gsub("^[ .,]+", "")
            if opts.timestamp and timestamp then line = _G.TEXT_MODE_A_STRING_TIMESTAMP:format(_G.date(opts.timestampFormat, timestamp), line) end
            return line, 1, 1, 1
        end
    end

    ---------------------------------------------------------------- PanelTemplates
    -- era: Blizzard_SharedXML/Classic/SharedUIPanelTemplates.lua; forever: Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua.
    -- Child regions are found as tab.Key or the global TabNameKey; a missing region or method is skipped (the fake frames may lack them).
    local function part(tab, key)
        local r = tab[key]
        if r ~= nil then return r end
        local n = call(tab, "GetName")
        if type(n) == "string" then return _G[n .. key] end
    end
    local function width(o) local w = call(o, "GetWidth") return type(w) == "number" and w or 0 end
    local function getTab(frame, i)
        local tabs = frame.Tabs
        if tabs and tabs[i] then return tabs[i] end
        local n = call(frame, "GetName")
        if type(n) == "string" then return _G[n .. "Tab" .. i] end
    end
    local ACTIVE = era and "Disabled" or "Active" -- the highlighted look: LeftActive (forever), LeftDisabled (era)
    local function showParts(tab, sides, show)
        for _, s in ipairs(sides) do call(part(tab, s), show and "Show" or "Hide") end
    end
    local BASE = { "Left", "Middle", "Right" }
    local LOOK = { ACTIVE == "Active" and "LeftActive" or "LeftDisabled", ACTIVE == "Active" and "MiddleActive" or "MiddleDisabled",
        ACTIVE == "Active" and "RightActive" or "RightDisabled" }
    local function placeText(tab, x, y, top)
        if tab.isTopTab and not era then y = -y - top end
        local text = part(tab, "Text")
        call(text, "SetPoint", "CENTER", tab, "CENTER", x or 0, y)
    end
    local function hideTooltip(tab)
        local tip = _G.GameTooltip
        if call(tip, "IsOwned", tab) then call(tip, "Hide") end
    end
    defs.PanelTemplates_DeselectTab = function(tab)
        showParts(tab, BASE, true)
        call(tab, "Enable")
        placeText(tab, tab.deselectedTextX, tab.deselectedTextY or 2, 6)
        showParts(tab, LOOK, false)
    end
    defs.PanelTemplates_SelectTab = function(tab)
        showParts(tab, BASE, false)
        call(tab, "Disable")
        call(tab, "SetDisabledFontObject", _G.GameFontHighlightSmall)
        placeText(tab, tab.selectedTextX, tab.selectedTextY or -3, 7)
        showParts(tab, LOOK, true)
        hideTooltip(tab)
    end
    -- (the end of the source's disabled state is cut from this reading: the highlighted look is hidden, unmeasured, chosen (gap W20))
    defs.PanelTemplates_SetDisabledTabState = function(tab)
        showParts(tab, BASE, true)
        call(tab, "Disable")
        call(tab, "SetDisabledFontObject", _G.GameFontDisableSmall)
        placeText(tab, tab.deselectedTextX, tab.deselectedTextY or 2, 6)
        showParts(tab, LOOK, false)
    end
    defs.PanelTemplates_UpdateTabs = function(frame)
        if not frame.selectedTab then return end
        for i = 1, frame.numTabs or 0 do
            local tab = getTab(frame, i)
            if tab then
                if tab.isDisabled then defs.PanelTemplates_SetDisabledTabState(tab)
                elseif i == frame.selectedTab then defs.PanelTemplates_SelectTab(tab)
                else defs.PanelTemplates_DeselectTab(tab) end
            end
        end
    end
    defs.PanelTemplates_SetTab = function(frame, id)
        frame.selectedTab = id
        defs.PanelTemplates_UpdateTabs(frame)
    end
    defs.PanelTemplates_GetSelectedTab = function(frame) return frame.selectedTab end
    defs.PanelTemplates_Tab_OnClick = function(self, frame) defs.PanelTemplates_SetTab(frame, self:GetID()) end
    -- era keeps only the count; forever also chains the tabs 3 points apart.
    defs.PanelTemplates_SetNumTabs = function(frame, numTabs)
        frame.numTabs = numTabs
        if not era then
            for i = 2, numTabs do
                local last, this = getTab(frame, i - 1), getTab(frame, i)
                if last and this then call(this, "SetPoint", "TOPLEFT", last, "TOPRIGHT", 3, 0) end
            end
        end
    end
    defs.PanelTemplates_DisableTab = function(frame, index)
        local tab = getTab(frame, index)
        if tab then tab.isDisabled = 1 end
        defs.PanelTemplates_UpdateTabs(frame)
    end
    defs.PanelTemplates_EnableTab = function(frame, index)
        local tab = getTab(frame, index)
        if tab then
            tab.isDisabled = nil
            call(tab, "SetDisabledFontObject", _G.GameFontHighlightSmall)
        end
        defs.PanelTemplates_UpdateTabs(frame)
    end
    defs.PanelTemplates_SetTabEnabled = function(frame, index, enabled)
        if enabled then defs.PanelTemplates_EnableTab(frame, index) else defs.PanelTemplates_DisableTab(frame, index) end
    end
    defs.PanelTemplates_HideTab = function(frame, index) call(getTab(frame, index), "Hide") end
    defs.PanelTemplates_ShowTab = function(frame, index) call(getTab(frame, index), "Show") end
    -- The width the tab takes: forever from the text plus 20 and padding, bounded by min and max; era from the text plus padding (24 by default).
    defs.PanelTemplates_TabResize = function(tab, padding, absoluteSize, minWidth, maxWidth, absoluteTextSize)
        local text = part(tab, "Text")
        if era then
            local left = part(tab, "Left") or tab.leftTexture
            local sides = 2 * width(left)
            local textWidth
            if absoluteTextSize then textWidth = absoluteTextSize else call(text, "SetWidth", 0); textWidth = width(text) end
            local w, tabWidth
            if absoluteSize then
                if absoluteSize < sides then w, tabWidth = 1, sides else w, tabWidth = absoluteSize - sides, absoluteSize end
                call(text, "SetWidth", w)
            else
                w = textWidth + (padding or 24)
                if maxWidth and w > maxWidth then w = maxWidth + (padding or 24); call(text, "SetWidth", w) else call(text, "SetWidth", 0) end
                if minWidth and w < minWidth then w = minWidth end
                tabWidth = w + sides
            end
            call(part(tab, "Middle") or tab.middleTexture, "SetWidth", w)
            call(part(tab, "MiddleDisabled"), "SetWidth", w)
            call(tab, "SetWidth", tabWidth)
            call(tab.HighlightTexture or part(tab, "HighlightTexture"), "SetWidth", tabWidth)
            return
        end
        call(text, "SetWidth", absoluteTextSize or 0)
        local sw = call(text, "GetStringWidth")
        local textWidth = type(sw) == "number" and sw or 0
        local w = textWidth + 20 + (padding or 0)
        local sides = width(part(tab, "Left")) + width(part(tab, "Right"))
        minWidth = minWidth or sides
        if absoluteSize then
            if absoluteSize < sides then w = sides else w = absoluteSize end
            textWidth = w - 20 - (padding or 0)
        elseif maxWidth and w > maxWidth then
            w = maxWidth; textWidth = w - 20 - (padding or 0)
        elseif minWidth and w < minWidth then
            w = minWidth; textWidth = w - 20 - (padding or 0)
        end
        call(text, "SetWidth", textWidth)
        call(tab, "SetWidth", w)
    end

    ---------------------------------------------------------------- Tooltip helpers
    -- Blizzard_SharedXML/SharedTooltipTemplates.lua. Colors are the game's font colors, read when called (fallbacks: the game's values).
    local function color(name, r, g, b)
        return _G[name] or { GetRGB = function() return r, g, b end }
    end
    local function AddColoredLine(tooltip, text, c, wrap, leftOffset)
        local r, g, b = c:GetRGB()
        if wrap == nil then wrap = true end
        tooltip:AddLine(text, r, g, b, wrap, leftOffset)
    end
    defs.GameTooltip_AddColoredLine = AddColoredLine
    local function tooltipHelpers(late)
        late.GameTooltip_AddColoredDoubleLine = function(tip, left, right, leftColor, rightColor, wrap, offset)
            local lr, lg, lb = leftColor:GetRGB()
            local rr, rg, rb = rightColor:GetRGB()
            if wrap == nil then wrap = true end
            tip:AddDoubleLine(left, right, lr, lg, lb, rr, rg, rb, wrap, offset)
        end
        late.SharedTooltip_SetBackdropStyle = function(tip, style, embedded)
            style = style or {}
            local slice = tip.NineSlice
            if embedded or tip.IsEmbedded then slice:Hide()
            else
                local util = _G.NineSliceUtil
                util.ApplyLayout(slice, util.GetLayout(style.layoutType or "TooltipDefaultLayout"))
                slice:Show()
            end
            local r, g, b = _G.TOOLTIP_DEFAULT_BACKGROUND_COLOR:GetRGB()
            slice:SetCenterColor(r, g, b, 1)
            local function overlay(texture, side)
                if not texture then return end
                local key = "overlayAtlas" .. side
                if not style[key] then texture:Hide(); return end
                texture:SetAtlas(style[key], true)
                texture:SetScale(style[key .. "Scale"] or 1)
                texture:SetPoint("CENTER", tip, side:upper(), style[key .. "XOffset"] or 0, style[key .. "YOffset"] or 0)
                texture:Show()
            end
            overlay(tip.TopOverlay, "Top")
            overlay(tip.BottomOverlay, "Bottom")
            local p = style.padding
            if p then tip:SetPadding(p.right, p.bottom, p.left, p.top) end
        end
        -- Blizzard_MoneyFrame/{Classic,Mainline}/MoneyFrame.lua
        late.MoneyFrame_SetMaxDisplayWidth = function(frame, width) frame.maxDisplayWidth = width end
        -- Blizzard_SharedXML/BindingUtil.lua and Blizzard_MicroMenu/*/MainMenuBarMicroButtons.lua
        late.GetBindingKeyForAction = function(action, useNotBound, parentheses)
            local key = _G.GetBindingKey(action)
            if key then key = _G.GetBindingText(key)
            elseif useNotBound then key = _G.NOT_BOUND end
            if key and parentheses then return "(" .. key .. ")" end
            return key
        end
        late.FormatBindingKeyIntoText = function(text, action, format, keyFormat, useNotBound, parentheses)
            local key = _G.GetBindingKeyForAction(action, useNotBound, parentheses)
            if not key then return text end
            return (format or "%s %s"):format(text, (keyFormat or "%s"):format(key))
        end
        late.MicroButtonTooltipText = function(text, action)
            return _G.FormatBindingKeyIntoText(text, action, "%s %s", _G.NORMAL_FONT_COLOR_CODE .. "(%s)" .. _G.FONT_COLOR_CODE_CLOSE)
        end
    end
    defs.GameTooltip_AddBlankLinesToTooltip = function(tooltip, n)
        if n ~= nil then for _ = 1, n do tooltip:AddLine(" ") end end
    end
    defs.GameTooltip_AddBlankLineToTooltip = function(tooltip) defs.GameTooltip_AddBlankLinesToTooltip(tooltip, 1) end
    defs.GameTooltip_SetTitle = function(tooltip, text, overrideColor, wrap)
        tooltip:ClearLines()
        AddColoredLine(tooltip, text, overrideColor or color("HIGHLIGHT_FONT_COLOR", 1, 1, 1), wrap)
    end
    defs.GameTooltip_AddNormalLine = function(t, text, wrap, off) AddColoredLine(t, text, color("NORMAL_FONT_COLOR", 1, 0.82, 0), wrap, off) end
    defs.GameTooltip_AddHighlightLine = function(t, text, wrap, off) AddColoredLine(t, text, color("HIGHLIGHT_FONT_COLOR", 1, 1, 1), wrap, off) end
    defs.GameTooltip_AddErrorLine = function(t, text, wrap, off) AddColoredLine(t, text, color("RED_FONT_COLOR", 1, 0.1, 0.1), wrap, off) end
    defs.GameTooltip_AddInstructionLine = function(t, text, wrap, off) AddColoredLine(t, text, color("GREEN_FONT_COLOR", 0.1, 1, 0.1), wrap, off) end
    defs.GameTooltip_AddDisabledLine = function(t, text, wrap, off) AddColoredLine(t, text, color("DISABLED_FONT_COLOR", 0.5, 0.5, 0.5), wrap, off) end
    defs.GameTooltip_AddBodyLine = defs.GameTooltip_AddNormalLine
    defs.GameTooltip_Hide = function() call(_G.GameTooltip, "Hide") end

    ---------------------------------------------------------------- UI panels
    -- ShowUIPanel / HideUIPanel (UIParent.lua). Measured (gap W24, Era 1.15.9.71313 and Forever 1.60.1.71309): a hidden panel in
    -- UIPanelWindows with area "left" is laid out at one anchor, TOPLEFT of UIParent at 16, -116, and gets the attribute
    -- "UIPanelLayout-defined" true; HideUIPanel hides it and keeps the anchor. Other areas only show (chosen, gap W24).
    do
        local state = env.st or {}
        local areas = { left = "left", center = "center", right = "right", doublewide = "doublewide", full = "fullscreen" }
        local function attributes(frame)
            local windows, name = _G.UIPanelWindows, call(frame, "GetName")
            local entry = windows and name and windows[name]
            if type(entry) ~= "table" then return end
            if not frame:GetAttribute("UIPanelLayout-defined") then
                frame:SetAttributeNoHandler("UIPanelLayout-defined", true)
                for key, value in pairs(entry) do frame:SetAttributeNoHandler("UIPanelLayout-" .. key, value) end
            end
            return true
        end
        if env.level9 then
            state.panelSlots = {}
            env.panelDefs = {
                ToggleUIPanel = function(frame)
                    if frame:IsShown() then _G.HideUIPanel(frame) else _G.ShowUIPanel(frame) end
                end,
                RegisterUIPanel = function(frame, entry)
                    local name = frame:GetName()
                    if not _G.UIPanelWindows[name] then _G.UIPanelWindows[name] = entry end
                end,
                SetUIPanelAttribute = function(frame, key, value)
                    if attributes(frame) then frame:SetAttributeNoHandler("UIPanelLayout-" .. key, value) end
                end,
                GetUIPanel = function(key) return rawget(state.panelSlots, key) end,
                CanOpenPanels = function()
                    local full = _G.GetUIPanel("fullscreen")
                    if full and full:GetAttribute("UIPanelLayout-allowOtherPanels") ~= 1 then return false end
                    local center = _G.GetUIPanel("center")
                    return not center or center:GetAttribute("UIPanelLayout-area") ~= "center"
                        or not not center:GetAttribute("UIPanelLayout-allowOtherPanels")
                end,
                IsOptionFrameOpen = function()
                    if call(_G.GameMenuFrame, "IsShown") or call(_G.SettingsPanel, "IsShown") or call(_G.KeyBindingFrame, "IsShown") then return 1 end
                end,
            }
            tooltipHelpers(env.panelDefs)
        end
        defs.ShowUIPanel = function(frame)
            if not frame then return end
            if attributes(frame) then
                local slot = areas[frame:GetAttribute("UIPanelLayout-area")]
                if slot then state.panelSlots[slot] = frame end
                if slot == "left" and not frame:IsShown() then
                    frame:ClearAllPoints()
                    frame:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 16, -116)
                end
            end
            frame:Show()
        end
        defs.HideUIPanel = function(frame)
            if not frame then return end
            if env.level9 then
                for _, slot in pairs(areas) do
                    if state.panelSlots[slot] == frame then state.panelSlots[slot] = nil end
                end
            end
            frame:Hide()
        end
    end

    -- Classic and Mainline DressUpFrames. Model handoff and player mode only.
    if env.level9 then
        function defs.DressUpTexturePath(race)
            local alias = era and { Gnome = "Dwarf", GNOME = "Dwarf", Troll = "Orc", TROLL = "Orc" }
            return "Interface\\DressUpFrame\\DressUpBackground-" .. ((alias and alias[race]) or race or "Orc")
        end
        local function accepts(frame)
            local parent = frame and frame.parentFrame
            if not parent then return false end
            if not era and parent.ShouldAcceptDressUp then return parent:ShouldAcceptDressUp() end
            return parent:IsShown()
        end
        local function target()
            if accepts(_G.SideDressUpFrame) then return _G.SideDressUpFrame end
            if not era and accepts(_G.TransmogAndMountDressupFrame) then return _G.TransmogAndMountDressupFrame end
            return _G.DressUpFrame
        end
        if era then
            local function show(frame, model)
                if frame.mode == "player" and frame:IsShown() then return end
                frame.mode = "player"
                call(frame.ResetButton, "Show")
                _G.ShowUIPanel(frame)
                if frame == _G.DressUpFrame then model:SetPosition(0, 0, 0) end
                model:SetUnit("player")
            end
            function defs.DressUpFrame_Show() show(_G.DressUpFrame, _G.DressUpModelFrame) end
            function defs.DressUpVisual(...)
                local frame = target()
                local model = frame == _G.SideDressUpFrame and _G.SideDressUpModel or _G.DressUpModelFrame
                show(frame, model)
                model:TryOn(...)
                return true
            end
        else
            function defs.DressUpFrame_Show(frame, appearances, refresh, link)
                if not refresh and frame:IsShown() and (call(frame, "GetMode") or frame.mode) == "player" then return end
                frame.mode, frame.lastLink = "player", link
                call(frame, "SetLastLink", link)
                call(frame, "SetMode", "player")
                _G.ShowUIPanel(frame)
                if not frame.ModelScene then frame.ModelScene = _G.CreateFrame("ModelScene", nil, frame) end
                local scene = frame.ModelScene
                -- Generic census member lookups can manufacture new frames. Keep one player actor.
                if not rawget(scene, "GetPlayerActor") and (frame == _G.DressUpFrame or frame == _G.SideDressUpFrame or not scene.GetPlayerActor) then
                    local actor = scene:CreateActor()
                    scene.GetPlayerActor = function() return actor end
                end
                local actor = scene:GetPlayerActor()
                if actor then
                    call(actor, "SetModelByUnit", "player", false, true)
                    for slot, id in pairs(appearances or {}) do call(actor, "SetItemTransmogInfo", { appearanceID = id }, slot) end
                end
            end
            function defs.DressUpVisualLink(forced, link, ...)
                local frame = forced or target()
                defs.DressUpFrame_Show(frame, nil, false, link)
                local actor = frame.ModelScene:GetPlayerActor()
                if not actor then return false end
                if actor:TryOn(link, ...) ~= _G.Enum.ItemTryOnReason.Success then
                    call(_G.UIErrorsFrame, "AddExternalErrorMessage", _G.ERR_NOT_EQUIPPABLE)
                end
                return true
            end
            function defs.DressUpVisual(...) return defs.DressUpVisualLink(nil, ...) end
        end
        function defs.DressUpItemLink(link, forced)
            if not link then return false end
            if era then return _G.C_Item.IsDressableItem(link) and defs.DressUpVisual(link) or false end
            if _G.C_Item.IsDressableItemByID(link) then return defs.DressUpVisualLink(forced, link) end
            local housing = _G.HousingFramesUtil
            return housing and housing.PreviewHousingItem and housing.PreviewHousingItem(link) or false
        end
    end

    ---------------------------------------------------------------- Numbers, time, names
    local function sep() return _G.LARGE_NUMBER_SEPERATOR or "," end
    -- BreakUpLargeNumbers, measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71309, gap M8). Forever: every triple of the whole part gets the
    -- separator ("1,234,567,890"), the sign stays, a number over 999 loses its decimals; Era: no separator at all and no sign (1234567 reads
    -- "1234567", -5 reads "5", 1234.5 reads "1234.5"). Under 1000 both keep two decimals, cut not rounded, with trailing zeros dropped
    -- (that part is the wiki's; unmeasured, chosen, gap M8).
    defs.BreakUpLargeNumbers = function(n)
        if env.level9 and n == nil then
            error(era and "Usage: BreakUpLargeNumbers(number[, natural])" or
                "bad argument #1 to '?' (Usage: local result = BreakUpLargeNumbers(largeNumber [, natural]))", 2)
        end
        n = tonumber(n) or 0
        local european = env.level9 and _G.IsEuropeanNumbers and _G.IsEuropeanNumbers()
        local decimal = european and "," or (_G.DECIMAL_SEPERATOR or ".")
        if era then n = math.abs(n) end
        if math.abs(n) < 1000 then
            local cut = (n < 0 and ceil(n * 100) or floor(n * 100)) / 100
            local s = string.format("%.2f", cut):gsub("0+$", ""):gsub("%.$", "")
            return (s:gsub("%.", decimal))
        end
        if era then
            local s = string.format("%.14g", n)
            return european and (s:gsub("%.", decimal)) or s
        end
        local s = string.format(env.level9 and "%.0f" or "%d", floor(math.abs(n)))
        local out = ""
        while #s > 3 do out = (european and "." or sep()) .. s:sub(-3) .. out; s = s:sub(1, -4) end
        return (n < 0 and "-" or "") .. s .. out
    end
    -- Measured on both clients (CTSample strings, #1108): one decimal, rounded. The second argument gives the whole part; Era then shows the sign,
    -- and Forever writes 1e10 as "10 billion" and 1e15 as "1000 trillion". Which other numbers get a word is not measured (gap M8): only whole
    -- billions and trillions do here.
    if env.level10 then
        local before = defs.BreakUpLargeNumbers
        defs.BreakUpLargeNumbers = function(n, natural)
            if n == nil then return before(n) end
            n = tonumber(n) or 0
            if natural then n = n < 0 and ceil(n) or floor(n) end
            if not era and natural then
                for _, word in ipairs({ { 1e12, "%.0f trillion" }, { 1e9, "%.0f billion" } }) do
                    if n >= word[1] and n % word[1] == 0 then return (word[2]:format(n / word[1])) end
                end
            end
            if not era and math.abs(n) >= 1000 then return before(n) end
            if era and not natural then n = math.abs(n) end
            local s = string.format("%.1f", n):gsub("%.0$", ""):gsub("^%-0$", "0")
            if not era and math.abs(tonumber(s)) >= 1000 then return before(tonumber(s)) end -- 999.96: assumed (gap M8)
            local european = _G.IsEuropeanNumbers and _G.IsEuropeanNumbers()
            return (s:gsub("%.", european and "," or _G.DECIMAL_SEPERATOR or "."))
        end
    end
    -- Blizzard_SharedXML/FormattingUtil.lua: every group of three gets the separator.
    defs.FormatLargeNumber = function(amount)
        amount = tostring(amount)
        local len = amount:len()
        local out = ""
        for i = 4, len, 3 do out = sep() .. amount:sub(-(i - 1), -(i - 3)) .. out end
        return amount:sub(1, (len % 3 == 0) and 3 or (len % 3)) .. out
    end

    -- Blizzard_SharedXML/TimeUtil.lua SecondsToTime (era and forever read the same). The game's format strings are used when the
    -- client has them; else the enUS text. The |4singular:plural; escape is resolved here, as the game does when it draws text.
    local function unit(name, fallback, n)
        local s = (_G[name] or fallback):format(n)
        return (s:gsub("|4([^:;]*):([^;]*);", function(one, many) return n == 1 and one or many end))
    end
    defs.SecondsToTime = function(seconds, noSeconds, notAbbreviated, maxCount, roundUp)
        local DAY, HOUR, MIN = _G.SECONDS_PER_DAY or 86400, _G.SECONDS_PER_HOUR or 3600, _G.SECONDS_PER_MIN or 60
        local delim = _G.TIME_UNIT_DELIMITER or " "
        local time, count = "", 0
        seconds = roundUp and ceil(seconds) or floor(seconds)
        maxCount = maxCount or 2
        local threshold = maxCount > 1 and 1.0 or 1.5 -- one term only: 1.5 min/hr/day before the next unit
        local function step(size, abbr, abbrFallback, full, fullFallback)
            local n = (count == maxCount and roundUp) and ceil(seconds / size) or floor(seconds / size)
            if time ~= "" then time = time .. delim end
            time = time .. (notAbbreviated and unit(full, fullFallback, n) or unit(abbr, abbrFallback, n))
            seconds = seconds % size
        end
        if seconds >= DAY * threshold then
            count = count + 1; step(DAY, "DAYS_ABBR", "%d |4Day:Days;", "D_DAYS", "%d |4Day:Days;")
        end
        if count < maxCount and seconds >= HOUR * threshold then
            count = count + 1; step(HOUR, "HOURS_ABBR", "%d |4Hr:Hr;", "D_HOURS", "%d |4Hour:Hours;")
        end
        if count < maxCount and seconds >= MIN * threshold then
            count = count + 1; step(MIN, "MINUTES_ABBR", "%d |4Min:Min;", "D_MINUTES", "%d |4Minute:Minutes;")
        end
        if count < maxCount and seconds > 0 and not noSeconds then
            if time ~= "" then time = time .. delim end
            time = time .. (notAbbreviated and unit("D_SECONDS", "%d |4Second:Seconds;", seconds) or unit("SECONDS_ABBR", "%d |4Sec:Sec;", seconds))
        end
        return time
    end

    -- Wiki "API Ambiguate" table. A name with no realm is on the player's realm. The guild is not known offline, so the
    -- "other guild" column applies (unmeasured, chosen, gap C7). Measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71309, gap M8): "all" and
    -- "mail" give the name as it was written, the player's own realm kept when it is there and none added when it is not ("short" drops
    -- every realm; "none" and an unknown context keep another realm). craftingorder is unmeasured and reads as mail (gap M8).
    defs.Ambiguate = function(fullName, context)
        local name, realm = fullName:match("^(.-)%-(.+)$")
        if not name then name = fullName end
        local mine
        if _G.GetNormalizedRealmName then mine = _G.GetNormalizedRealmName() end
        if mine == nil and _G.GetRealmName then mine = (_G.GetRealmName() or ""):gsub("[%s%-]", "") end
        local same = realm == nil or realm == mine
        if context == "short" then return name end
        if context == "all" or context == "mail" or context == "craftingorder" then return fullName end
        if same then return name end
        return name .. "-" .. realm
    end

    ---------------------------------------------------------------- Texture markup
    -- Blizzard_SharedXMLBase/TextureUtil.lua (era and forever read the same): the |T and |A escapes a font string draws.
    defs.CreateSimpleTextureMarkup = function(file, width, height, xOffset, yOffset)
        return ("|T%s:%d:%d:%d:%d|t"):format(file, height or width, width, xOffset or 0, yOffset or 0)
    end
    defs.CreateTextureMarkup = function(file, fileWidth, fileHeight, width, height, left, right, top, bottom, xOffset, yOffset)
        local fw, fh = tonumber(fileWidth) or 0, tonumber(fileHeight) or 0
        return ("|T%s:%d:%d:%d:%d:%d:%d:%d:%d:%d:%d|t"):format(tostring(file or ""), tonumber(height) or 0, tonumber(width) or 0,
            tonumber(xOffset) or 0, tonumber(yOffset) or 0, fw, fh,
            (tonumber(left) or 0) * fw, (tonumber(right) or 0) * fw, (tonumber(top) or 0) * fh, (tonumber(bottom) or 0) * fh)
    end
    -- Any vertex color adds all three (a missing red or green is 0; a missing blue stays nil and fails the format, as in the game).
    defs.CreateAtlasMarkup = function(atlasName, width, height, offsetX, offsetY, rVertexColor, gVertexColor, bVertexColor)
        if rVertexColor or gVertexColor or bVertexColor then
            return ("|A:%s:%d:%d:%d:%d:%d:%d:%d|a"):format(atlasName, height or 0, width or 0, offsetX or 0, offsetY or 0,
                rVertexColor or 0, gVertexColor or 0, bVertexColor)
        end
        return ("|A:%s:%d:%d:%d:%d|a"):format(atlasName, height or 0, width or 0, offsetX or 0, offsetY or 0)
    end

    -- Shared/CompactUnitFrame and EditModeManager. Model layout on the supplied
    -- regions. The renderers and the private aura anchors belong to the frame.
    if env.level9 then
        local era = env.client == "era"
        local function private(frame, avoid)
            if era then return call(frame, "UpdatePrivateAuras", true, avoid) end
            frame.avoidPrivateAuraAnchorChange = avoid
            call(frame, "UpdatePrivateAuras", true)
            frame.avoidPrivateAuraAnchorChange = nil
        end
        function defs.CompactUnitFrame_IsPvpFrame(f) return f.groupType == _G.CompactRaidGroupTypeEnum.Arena end
        function defs.CompactUnitFrame_IsPartyFrame(f)
            local g = _G.CompactRaidGroupTypeEnum
            return f.groupType == g.Raid or f.groupType == g.Party
        end
        function defs.CompactUnitFrame_CheckNeedsUpdate(f)
            local pending = f.OnUpdate or f.readyCheckDecay or f.aurasDirty or f.healthDirty or f.healPredictionDirty
            if pending ~= f.needsUpdate then
                f.needsUpdate = pending
                f:SetScript("OnUpdate", pending and (f.OnUpdate or _G.CompactUnitFrame_OnUpdate) or nil)
            end
        end
        function defs.CompactUnitFrame_CheckReadyCheckDecay(f, elapsed)
            if not f.readyCheckDecay then return end
            if f.readyCheckDecay > 0 then f.readyCheckDecay = f.readyCheckDecay - elapsed
            else f.readyCheckDecay = nil; _G.CompactUnitFrame_UpdateReadyCheck(f) end
        end
        function defs.CompactUnitFrame_OnUpdate(f, elapsed)
            _G.CompactUnitFrame_CheckReadyCheckDecay(f, elapsed)
            if f.aurasDirty then private(f, true); f.aurasDirty = false end
            if f.healthDirty then _G.CompactUnitFrame_UpdateHealth(f); f.healthDirty = false end
            if f.healPredictionDirty then _G.CompactUnitFrame_UpdateHealPrediction(f); f.healPredictionDirty = false end
            _G.CompactUnitFrame_CheckNeedsUpdate(f)
        end
        for suffix, key in pairs({ Auras = "aurasDirty", Health = "healthDirty", HealPrediction = "healPredictionDirty" }) do
            defs["CompactUnitFrame_Set" .. suffix .. "Dirty"] = function(f)
                f[key] = true
                _G.CompactUnitFrame_CheckNeedsUpdate(f)
            end
        end
        function defs.CompactUnitFrame_SetOptionTable(f, options)
            f.optionTable = options
            _G.CompactUnitFrame_SetAurasDirty(f)
        end
        for suffix, key in pairs({ Buffs = "maxBuffs", Debuffs = "maxDebuffs", DispelDebuffs = "maxDispelDebuffs" }) do
            defs["CompactUnitFrame_SetMax" .. suffix] = function(f, n)
                if f[key] ~= n then f[key] = n; private(f, true) end
            end
        end
        function defs.CompactUnitFrameLayoutTemplates_LayoutFrameElement(f, region, layout, part)
            if type(region) ~= "table" then return end
            local styles = _G.Enum.RaidAuraOrganizationType
            region:ClearAllPoints()
            if part == "Role" then
                local right = layout == styles.BuffsRightDebuffsLeft
                region:SetPoint(right and "TOPRIGHT" or "TOPLEFT", right and -3 or 3, -2)
            elseif part == "Name" then
                region:SetJustifyH(layout == styles.Legacy and "LEFT" or "CENTER")
                if layout == styles.BuffsTopDebuffsBottom then region:SetPoint("CENTER", f, "CENTER")
                elseif layout == styles.BuffsRightDebuffsLeft then
                    local pad = 3 + (call(f.roleIcon, "GetWidth") or 0)
                    region:SetPoint("TOPLEFT", f, "TOPLEFT", pad, -3)
                    region:SetPoint("TOPRIGHT", f, "TOPRIGHT", -pad, -3)
                else
                    region:SetPoint("TOPLEFT", f.roleIcon, "TOPRIGHT", 0, -1)
                    region:SetPoint("TOPRIGHT", -3, -3)
                end
            end
        end
        local function absorbs(f, mini)
            for key, atlas in pairs({ myHealAbsorb="raidframe-absorb-fill", myHealAbsorbOverlay="RaidFrame-Absorb-Overlay",
                totalAbsorb="raidframe-shield-fill", totalAbsorbOverlay="RaidFrame-Shield-Overlay",
                overAbsorbGlow="RaidFrame-Shield-Overshield", overHealAbsorbGlow="RaidFrame-Absorb-Overabsorb" }) do
                local r = f[key]
                if r then r:ClearAllPoints(); r:SetAtlas(atlas) end
            end
            if f.totalAbsorb then f.totalAbsorb.overlay = f.totalAbsorbOverlay end
            call(f.totalAbsorbOverlay, "SetAllPoints", f.totalAbsorb)
            call(f.myHealAbsorbOverlay, "SetAllPoints", f.myHealAbsorb)
            for key, x in pairs({ overAbsorbGlow = -7, overHealAbsorbGlow = 7 }) do
                local r = f[key]
                if r then
                    r:SetBlendMode("ADD")
                    r:SetWidth(16)
                    for _, edge in ipairs({"TOP", "BOTTOM"}) do
                        r:SetPoint(edge .. (x < 0 and "LEFT" or "RIGHT"), f.healthBar, edge .. (x < 0 and "RIGHT" or "LEFT"), x, 0)
                    end
                end
            end
            local other = mini and _G.CUF_OTHER_HEAL_PREDICTION_COLOR_MINI or _G.CUF_OTHER_HEAL_PREDICTION_COLOR
            for key, color in pairs({ myHealPrediction = _G.CUF_MY_HEAL_PREDICTION_COLOR, otherHealPrediction = other }) do
                local r = f[key]
                if r then r:ClearAllPoints(); r:SetColorTexture(color.r, color.g, color.b, color.a) end
            end
        end
        -- CompactUnitFrame.lua uses the same absorb elements on mini frames,
        -- with half-height health bars and no reserved power bar space.
        function defs.DefaultCompactMiniFrameSetup(f)
            _G.CompactUnitFrame_SetOptionTable(f, _G.DefaultCompactMiniFrameOptions)
            f.powerBarUsedHeight = 0
            f:SetAlpha(1)
            local manager = _G.EditModeManagerFrame
            local width = tonumber(call(manager, "GetRaidFrameWidth", f.groupType, 72))
            local height = tonumber(call(manager, "GetRaidFrameHeight", f.groupType, 36))
            f:SetSize(width and width > 0 and width or 72, height and height > 0 and height / 2 or 18)
            f.name:SetPoint("LEFT", 5, 1)
            f.name:SetPoint("RIGHT", -3, 1)
            f.name:SetHeight(12)
            f.name:SetJustifyH("LEFT")
            f.healthBar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
            f.healthBar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
            call(f.healthBar:GetStatusBarTexture(), "SetDrawLayer", "BORDER")
            call(f.TempMaxHealthLoss, "SetShouldAdjustHealthBarAnchor", -1, 1)
            call(f.TempMaxHealthLoss, "InitializeMaxHealthLossBar", f, f.healthBar)
            call(call(f.TempMaxHealthLoss, "GetStatusBarTexture"), "SetAtlas", "raidframe-MaximumHealthReduction-Overlay")
            absorbs(f, true)
        end
        function defs.DefaultCompactUnitFrameSetup(f, avoid)
            local options = _G.DefaultCompactUnitFrameOptions
            if era then options.updateAllSetupFunc = _G.DefaultCompactUnitFrameSetup
            else f.updateAllSetupFunc, f.updateAllSetupFuncArg = _G.DefaultCompactUnitFrameSetup, nil end
            _G.CompactUnitFrame_SetOptionTable(f, options)
            local manager, group = _G.EditModeManagerFrame, f.groupType
            local function size(method, minimum)
                return math.max(minimum, tonumber(call(manager, method, group, minimum)) or 0)
            end
            local function icon(key, limit)
                local scale = tonumber(call(manager, "GetRaidFrameIconScale", group, 1, _G.Enum.EditModeUnitFrameSetting[key]))
                return scale and scale > 0 and math.max(.5, math.min(limit, scale)) or 1
            end
            local width, height = size("GetRaidFrameWidth", 72), size("GetRaidFrameHeight", 36)
            local scale = math.min(width / 72, height / 36)
            local layout = tonumber(call(manager, "GetRaidFrameAuraOrganizationType", group)) or _G.Enum.RaidAuraOrganizationType.Legacy
            local arena = _G.CompactUnitFrame_IsPvpFrame(f)
            local opts = _G.DefaultCompactUnitFrameSetupOptions
            f:SetSize(width, height)
            f:SetAlpha(1)
            local power, health = f.powerBar, f.healthBar
            if power then
                local healers = opts[arena and "pvpDisplayOnlyHealerPowerBars" or "displayOnlyHealerPowerBars"]
                local show = opts[arena and "pvpDisplayPowerBar" or "displayPowerBar"]
                if show == nil then show = not arena end
                power:SetShown(show and (not healers or _G.UnitGroupRolesAssigned(f.unit) == "HEALER"))
                if power:IsShown() then
                    local border = call(manager, "ShouldRaidFrameDisplayBorder", group) == true
                    call(power:GetStatusBarTexture(), "SetDrawLayer", "BORDER")
                    power:SetPoint("TOPLEFT", health, "BOTTOMLEFT", 0, border and -2 or 0)
                    power:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
                end
            end
            local used = power and power:IsShown() and 8 or 0
            f.powerBarUsedHeight = used
            if health then
                health:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
                health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, used + 1)
                call(health:GetStatusBarTexture(), "SetDrawLayer", "BORDER")
            end
            call(f.TempMaxHealthLoss, "SetShouldAdjustHealthBarAnchor", -1, used + 1)
            call(f.TempMaxHealthLoss, "InitializeMaxHealthLossBar", f, health)
            call(call(f.TempMaxHealthLoss, "GetStatusBarTexture"), "SetAtlas", "raidframe-MaximumHealthReduction-Overlay")
            absorbs(f)
            local place = _G.CompactUnitFrameLayoutTemplates_LayoutFrameElement or defs.CompactUnitFrameLayoutTemplates_LayoutFrameElement
            place(f, f.roleIcon, layout, "Role")
            place(f, f.name, layout, "Name")
            local status = f.statusText
            if status then
                status.cachedBaseFontSize = status.cachedBaseFontSize or select(2, status:GetFont())
                local h = status.cachedBaseFontSize * scale
                status:SetHeight(h)
                status:SetFontHeight(h)
                status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 3, height / 3 - 2)
                status:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, height / 3 - 2)
            end
            call(f.readyCheckIcon, "ClearAllPoints")
            call(f.readyCheckIcon, "SetPoint", "BOTTOM", f, "BOTTOM", 0, height / 3 - 4)
            call(f.readyCheckIcon, "SetSize", 20 * scale, 20 * scale)
            _G.CompactUnitFrame_SetMaxBuffs(f, arena and 0 or 6)
            _G.CompactUnitFrame_SetMaxDebuffs(f, 5)
            _G.CompactUnitFrame_SetMaxDispelDebuffs(f, arena and 0 or 3)
            local function setting(key, value)
                f[key:sub(1, 1):lower() .. key:sub(2)] = value
                call(f, "Set" .. key, value)
            end
            local center = 22 * scale
            if era then
                local factor = icon("IconSize", 2)
                setting("BorderScale", factor)
                setting("AuraSize", 11 * factor)
            else
                for _, kind in ipairs({"Debuff", "Buff"}) do
                    local factor = icon(kind .. "IconSize", 2)
                    setting(kind .. "BorderScale", factor)
                    setting(kind .. "AuraSize", 11 * factor)
                end
            end
            setting(era and "CenterDefensiveAuraSize" or "BigDefensiveAuraSize", center * icon("BigDefensiveIconSize", 1))
            setting("AuraOrganizationType", layout)
            setting("PowerBarUsedHeight", used)
            private(f, era and avoid or nil)
            call(f.centerStatusIcon, "SetSize", center, center)
            if not era then call(f.pingIconFrame, "SetGUIDMatch", function(id) return f.unit and id == _G.UnitGUID(f.unit) end) end
        end
    end

    if env.level9 then
        -- UIParent sorts Era choices. GameDialogDefsUtil applies the same ordering on Forever.
        local function sortedResurrections()
            local rows = _G.C_DeathInfo.GetSelfResurrectOptions()
            if not rows then return nil end
            table.sort(rows, function(a, b)
                if a.canUse ~= b.canUse then return a.canUse end
                if a.isLimited ~= b.isLimited then return not a.isLimited end
                return (a.priority or 0) < (b.priority or 0)
            end)
            return rows
        end
        if env.client == "era" then defs.GetSortedSelfResurrectOptions = sortedResurrections end
        defs.GameDialogDefsUtil = { GetSelfResurrectDialogOptions = function()
            local rows = sortedResurrections()
            if not rows then return end
            if _G.C_InstanceEncounter.IsEncounterLimitingResurrections() then return rows[1], rows[2] end
            return rows[1]
        end }
        -- SharedXML DebugBarManager and UIParentUtil. Live UI only, outside the glue screens.
        local bars, manager = {}, {}
        defs.DebugBarManager = manager
        function manager:GetScreenScale() return _G.UIParent:GetScale() end
        function manager:GetInternalBarsHeight()
            local menu, capture = _G.DebugMenu, _G.C_Reveal
            local height = menu and menu.IsVisible() and menu.GetMenuHeight() or 0
            return height + (capture and capture:IsCapturing() and capture:GetTimeTrackHeight() or 0)
        end
        function manager:GetScaledInternalBarsHeight() return self:GetInternalBarsHeight() * self:GetScreenScale() end
        function manager:CalculatePositions()
            for _, row in ipairs(bars) do row.shown, row.above = row.bar:GetDebugBarDisplayProperties() end
            table.sort(bars, function(a, b)
                if a.above ~= b.above then return a.above end
                if a.priority ~= b.priority then return a.priority > b.priority end
                return tostring(a.bar) < tostring(b.bar)
            end)
            local scale, internal = math.min(1, self:GetScreenScale()), self:GetInternalBarsHeight()
            local y, above = internal, 0
            for _, row in ipairs(bars) do
                if row.shown then
                    local bar = row.bar
                    bar:SetScale(scale)
                    bar:ClearAllPoints()
                    bar:SetPoint("TOPLEFT", 0, -y)
                    bar:SetPoint("TOPRIGHT", 0, -y)
                    y = y + bar:GetHeight()
                    if row.above then above = above + bar:GetHeight() end
                end
            end
            if _G.WorldFrame then
                _G.WorldFrame:SetPoint("TOPLEFT", 0, above > 0 and -(internal + above) * scale or 0)
            end
            self.totalHeight = y
        end
        function manager:GetTotalHeight()
            if not self.totalHeight then self:CalculatePositions() end
            return self.totalHeight
        end
        function manager:UpdateAnchors()
            self:CalculatePositions()
            _G.UpdateUIParentPosition()
            local console = _G.DeveloperConsole
            if console and console.UpdateAnchors then console:UpdateAnchors() end
        end
        function manager:AddBar(bar, priority)
            assert(bar and bar.GetDebugBarDisplayProperties, "Must have GetDebugBarDisplayProperties function")
            bars[#bars + 1] = {bar = bar, priority = priority or 0}
            self:UpdateAnchors()
        end
        function defs.GetNotchHeight()
            if not _G.C_UI.ShouldUIParentAvoidNotch() then return 0 end
            local bottom = select(4, _G.C_UI.GetTopLeftNotchSafeRegion())
            local height = select(2, _G.GetPhysicalScreenSize())
            return bottom / height * _G.UIParent:GetHeight()
        end
        function defs.GetUIParentOffset()
            return math.max(defs.GetNotchHeight(), _G.DebugBarManager:GetTotalHeight())
        end
        function defs.UpdateUIParentPosition()
            _G.UIParent:SetPoint("TOPLEFT", 0, -defs.GetUIParentOffset())
        end
    end

    ---------------------------------------------------------------- PixelUtil
    -- Blizzard_SharedXML/PixelUtil.lua (era and forever read the same). Sizes snap to whole screen pixels.
    local PU = {}
    -- 768 UI units tall over the physical height; a client with no GetPhysicalScreenSize is 1024x768 (unmeasured, chosen, gap W8).
    function PU.GetPixelToUIUnitFactor()
        local height = 768
        if _G.GetPhysicalScreenSize then
            local _, h = _G.GetPhysicalScreenSize()
            height = h
        end
        return 768.0 / height
    end
    function PU.GetNearestPixelSize(uiUnitSize, layoutScale, minPixels)
        if uiUnitSize == 0 and (not minPixels or minPixels == 0) then return 0 end
        local factor = PU.GetPixelToUIUnitFactor()
        local numPixels = floor((uiUnitSize * layoutScale) / factor + 0.5) -- Round
        if minPixels then
            if uiUnitSize < 0.0 then
                if numPixels > -minPixels then numPixels = -minPixels end
            elseif numPixels < minPixels then
                numPixels = minPixels
            end
        end
        return numPixels * factor / layoutScale
    end
    function PU.ConvertPixelsToUI(desiredPixels, layoutScale) return PU.GetNearestPixelSize(desiredPixels, layoutScale) end
    -- A region with no GetEffectiveScale is scale 1 (unmeasured, chosen, gap W8).
    local function scaleOf(region) return call(region, "GetEffectiveScale") or 1 end
    function PU.SetWidth(region, width, minPixels) region:SetWidth(PU.GetNearestPixelSize(width, scaleOf(region), minPixels)) end
    function PU.SetHeight(region, height, minPixels) region:SetHeight(PU.GetNearestPixelSize(height, scaleOf(region), minPixels)) end
    function PU.SetSize(region, width, height, minWidthPixels, minHeightPixels)
        PU.SetWidth(region, width, minWidthPixels)
        PU.SetHeight(region, height, minHeightPixels)
    end
    function PU.SetPoint(region, point, relativeTo, relativePoint, offsetX, offsetY, minOffsetXPixels, minOffsetYPixels)
        region:SetPoint(point, relativeTo, relativePoint, PU.GetNearestPixelSize(offsetX, scaleOf(region), minOffsetXPixels),
            PU.GetNearestPixelSize(offsetY, scaleOf(region), minOffsetYPixels))
    end
    -- Measured (gap W24, Era 1.15.9.71313 and Forever 1.60.1.71309): PixelUtil has no SetStatusBarValue, so none is made here.
    defs.PixelUtil = PU

    -- Levels 8 and lower keep the answers they gave before the CTProbe v19 measurements (#424): a plan that does not declare level 9
    -- keeps its old result. The measured answers above are level 9 only.
    if not env.level9 then
        defs.ShowUIPanel = function(frame) if frame then frame:Show() end end
        -- Wiki "API BreakUpLargeNumbers": groups the last two triples of the whole part ("1234,567,890"); under 1000 it keeps two decimals,
        -- cut not rounded (unmeasured, chosen, gap M8).
        defs.BreakUpLargeNumbers = function(n)
            n = tonumber(n) or 0
            if n < 1000 then
                local cut = floor(n * 100) / 100
                local s = string.format("%.2f", cut):gsub("0+$", ""):gsub("%.$", "")
                return (s:gsub("%.", _G.DECIMAL_SEPERATOR or "."))
            end
            local s = string.format("%d", floor(n))
            local out = s:sub(-3)
            local rest = s:sub(1, -4)
            if #rest > 0 then out = rest:sub(-3) .. sep() .. out; rest = rest:sub(1, -4) end
            if #rest > 0 then out = rest .. sep() .. out end
            return out
        end
        -- mail and craftingorder keep the realm; a realm-less name gets the player's (unmeasured, chosen, gap M8).
        defs.Ambiguate = function(fullName, context)
            local name, realm = fullName:match("^(.-)%-(.+)$")
            if not name then name = fullName end
            local mine
            if _G.GetNormalizedRealmName then mine = _G.GetNormalizedRealmName() end
            if mine == nil and _G.GetRealmName then mine = (_G.GetRealmName() or ""):gsub("[%s%-]", "") end
            local same = realm == nil or realm == mine
            if context == "short" then return name end
            if context == "mail" or context == "craftingorder" then
                realm = realm or mine
                return realm and (name .. "-" .. realm) or name
            end
            if same then return name end
            return name .. "-" .. realm
        end
        function PU.SetStatusBarValue(statusBar, value) statusBar:SetValue(value) end -- (unmeasured, chosen, gap W24)
    end

    ---------------------------------------------------------------- SecondsFormatter
    -- Blizzard_SharedXML/TimeUtil.lua (era and forever read the same). Strings come from _G when the client has them, else enUS.
    local SF = {
        Abbreviation = { None = 1, Truncate = 2, OneLetter = 3 },
        Interval = { Seconds = 1, Minutes = 2, Hours = 3, Days = 4 },
    }
    local SFC = { ZeroApproximationThreshold = 0, ConvertToLower = true, DontConvertToLower = false, RoundUpLastUnit = true,
        DontRoundUpLastUnit = false, RoundUpIntervals = true, DontRoundUpIntervals = false }
    -- per interval: seconds, then the _G names and enUS fallbacks of the none, truncated and one-letter strings
    local UNITS = {
        { 1, { "D_SECONDS", "%d |4Second:Seconds;" }, { "SECONDS_ABBR", "%d |4Sec:Sec;" }, { "SECOND_ONELETTER_ABBR", "%d s" } },
        { 60, { "D_MINUTES", "%d |4Minute:Minutes;" }, { "MINUTES_ABBR", "%d |4Min:Min;" }, { "MINUTE_ONELETTER_ABBR", "%d m" } },
        { 3600, { "D_HOURS", "%d |4Hour:Hours;" }, { "HOURS_ABBR", "%d |4Hr:Hr;" }, { "HOUR_ONELETTER_ABBR", "%d h" } },
        { 86400, { "D_DAYS", "%d |4Day:Days;" }, { "DAYS_ABBR", "%d |4Day:Days;" }, { "DAY_ONELETTER_ABBR", "%d d" } },
    }
    local function describe(interval)
        local u = UNITS[interval]
        if not u then return nil end
        local fmt = {}
        for i = 1, 3 do fmt[i] = _G[u[i + 1][1]] or u[i + 1][2] end
        return { seconds = u[1], formatString = fmt }
    end
    SF.IntervalDescription = {}
    for i = 1, #UNITS do SF.IntervalDescription[i] = describe(i) end
    -- The game draws |4one:many; by the number before it; text built here resolves it for the number it formats.
    -- At level 9 the escape stays in the text, such as "0 |4Second:Seconds;" (measured): only the drawn text is resolved.
    local function expand(text, n)
        if env.level9 then return text end
        return (text:gsub("|4([^:;]*):([^;]*);", function(one, many) return n == 1 and one or many end))
    end
    local SFM = {}
    function SFM:Init(approximationSeconds, defaultAbbreviation, roundUpLastUnit, convertToLower, roundUpIntervals)
        self:SetApproximationSeconds(approximationSeconds or 0)
        self:SetMinInterval(SF.Interval.Seconds)
        self:SetDefaultAbbreviation(defaultAbbreviation or SF.Abbreviation.None)
        self:SetCanRoundUpLastUnit(roundUpLastUnit or SFC.DontRoundUpLastUnit)
        self:SetCanRoundUpIntervals(roundUpIntervals or SFC.DontRoundUpIntervals)
        self:SetDesiredUnitCount(2)
        self:SetStripIntervalWhitespace(false)
        self:SetConvertToLower(convertToLower or false)
    end
    function SFM:SetStripIntervalWhitespace(strip) self.stripIntervalWhitespace = strip end
    function SFM:GetStripIntervalWhitespace() return self.stripIntervalWhitespace end
    function SFM:SetConvertToLower(v) self.convertToLower = v end
    function SFM:GetMaxInterval() return #UNITS end
    function SFM:GetIntervalDescription(interval) return describe(interval) end
    function SFM:GetIntervalSeconds(interval) local d = describe(interval) return d and d.seconds or nil end
    function SFM:CanApproximate(seconds) return seconds > 0 and seconds < self:GetApproximationSeconds() end
    function SFM:SetDefaultAbbreviation(v) self.defaultAbbreviation = v end
    function SFM:GetDefaultAbbreviation() return self.defaultAbbreviation end
    function SFM:SetApproximationSeconds(v) self.approximationSeconds = v end
    function SFM:GetApproximationSeconds() return self.approximationSeconds end
    function SFM:SetCanRoundUpLastUnit(v) self.roundUpLastUnit = v end
    function SFM:CanRoundUpLastUnit() return self.roundUpLastUnit end
    function SFM:SetCanRoundUpIntervals(v) self.roundUpIntervals = v end
    function SFM:CanRoundUpIntervals() return self.roundUpIntervals end
    function SFM:SetDesiredUnitCount(v) self.unitCount = v end
    function SFM:GetDesiredUnitCount() return self.unitCount end
    function SFM:SetMinInterval(v) self.minInterval = v end
    function SFM:GetMinInterval() return self.minInterval end
    function SFM:GetFormatString(interval, abbreviation, convertToLower)
        local text = describe(interval).formatString[abbreviation]
        if convertToLower then text = text:lower() end
        if (_G.TIME_UTIL_WHITE_SPACE_STRIPPABLE ~= false) and self:GetStripIntervalWhitespace() then text = text:gsub(" ", "") end
        return text
    end
    function SFM:FormatZero(abbreviation, convertToLower)
        local text = self:GetFormatString(self:GetMinInterval(0), abbreviation, convertToLower)
        return expand(text, 0):format(0)
    end
    function SFM:FormatMillseconds(ms, abbreviation) return self:Format(ms / 1000, abbreviation) end
    -- Format: the largest units first, up to the desired count; the last unit rounds up when asked; under the approximation
    -- threshold it is "< 2 minutes". (The game's own text for "<" is LESS_THAN_OPERAND, enUS "< %s".)
    function SFM:Format(seconds, abbreviation)
        if seconds == nil then return "" end
        seconds = ceil(seconds)
        abbreviation = abbreviation or self:GetDefaultAbbreviation()
        if seconds <= 0 then return self:FormatZero(abbreviation, self.convertToLower) end
        local minInterval, maxInterval = self:GetMinInterval(seconds), self:GetMaxInterval()
        if self:CanApproximate(seconds) then
            local interval = math.max(minInterval, SF.Interval.Minutes)
            while interval < maxInterval do
                if seconds > self:GetIntervalSeconds(interval + 1) then interval = interval + 1 else break end
            end
            local n = ceil(seconds / self:GetIntervalSeconds(interval))
            local unit = expand(self:GetFormatString(interval, abbreviation, self.convertToLower), n):format(n)
            return (_G.LESS_THAN_OPERAND or "< %s"):format(unit)
        end
        local output, appended = "", 0
        local desired = self:GetDesiredUnitCount(seconds)
        local units = {}
        for _, v in pairs(SF.Interval) do units[v] = 0 end
        local current = maxInterval
        while appended < desired and current >= minInterval do
            local size = self:GetIntervalSeconds(current)
            if seconds >= size then
                appended = appended + 1
                local quotient = seconds / size
                if self:CanRoundUpLastUnit() and (minInterval == current or appended == desired) then
                    units[current] = ceil(quotient)
                else
                    units[current] = floor(quotient)
                end
                seconds = math.fmod(seconds, size)
            end
            current = current - 1
        end
        if self:CanRoundUpIntervals() then -- 60 minutes become 1 hour, inside the shown band
            for interval, value in ipairs(units) do
                if value == self:GetIntervalSeconds(interval) then -- the source compares the count with the unit's seconds
                    if interval + 1 <= maxInterval then
                        units[interval + 1] = units[interval + 1] + 1
                        units[interval] = 0
                    end
                end
            end
        end
        for interval = #units, 1, -1 do
            local value = units[interval]
            if value > 0 then
                if output ~= "" then output = output .. (_G.TIME_UNIT_DELIMITER or " ") end
                output = output .. expand(self:GetFormatString(interval, abbreviation, self.convertToLower), value):format(value)
            end
        end
        if output == "" then return self:FormatZero(abbreviation, self.convertToLower) end -- no acceptable form
        return output
    end
    defs.SecondsFormatter, defs.SecondsFormatterConstants, defs.SecondsFormatterMixin = SF, SFC, SFM

    -- The level 9 (#410) definitions above (the bar-index getters, the ScrollBox and ScrollBar mixins, the ScrollUtil helpers) answer
    -- only at level 9: below it the names stay what main had (tests/test_level8_golden.lua). Level 9 sets them again further down.
    if not env.level9 then
        for _, name in ipairs({ "GetBonusBarIndex", "GetExtraBarIndex", "GetMultiCastBarIndex", "GetOverrideBarIndex", "GetTempShapeshiftBarIndex",
            "GetVehicleBarIndex", "ScrollBarMixin", "ScrollBoxBaseMixin", "ScrollBoxListMixin", "ScrollBoxMixin",
            "ScrollUtil.AddAcquiredFrameCallback", "ScrollUtil.AddInitializedFrameCallback", "ScrollUtil.AddLinearDragBehavior",
            "ScrollUtil.AddManagedScrollBarVisibilityBehavior", "ScrollUtil.AddReleasedFrameCallback", "ScrollUtil.AddResizableChildrenBehavior",
            "ScrollUtil.AddSelectionBehavior", "ScrollUtil.AddTreeDragBehavior", "ScrollUtil.InitDefaultLinearDragBehavior",
            "ScrollUtil.InitDefaultTreeDragBehavior", "ScrollUtil.InitScrollBar", "ScrollUtil.InitScrollBoxWithScrollBar",
            "ScrollUtil.InitScrollFrameWithScrollBar", "ScrollUtil.InitScrollingMessageFrameWithScrollBar",
            "ScrollUtil.RegisterScrollBoxWithScrollBar" }) do defs[name] = nil end
    end

    ---------------------------------------------------------------- Offline level 9 (#385-#393)
    -- Everything below answers only at level 9: levels 1-8 keep the stubs the census made (AGENTS.md, Compatibility).
    local before9 = {}
    for k, v in pairs(defs) do before9[k] = v end
    if env.level9 then
        -- UIPanelTemplates: position an inline link relative to its font region.
        defs.InlineHyperlinkFrame_OnEnter = function(self, link, text, font, left, bottom, width)
            local tip = self.tooltipFrame
            tip:SetOwner(self, "ANCHOR_PRESERVE")
            tip:ClearAllPoints()
            tip:SetPoint("BOTTOMLEFT", font, "TOPLEFT", left + width, bottom)
            tip:SetHyperlink(link)
        end
        defs.InlineHyperlinkFrame_OnLeave = function(self) self.tooltipFrame:Hide() end
        defs.InlineHyperlinkFrame_OnClick = function(self, link, text, button)
            if self.hasIconHyperlinks then
                local kind, id = link:match("(%a+):(%d+)")
                local get = not era and _G.C_CurrencyInfo and _G.C_CurrencyInfo.GetCurrencyLink or _G.GetCurrencyLink
                local full = kind == "currency" and get and get(id)
                if full then _G.HandleModifiedItemClick(full); return end
            end
            _G.SetItemRef(link, text, button)
        end

        -- Blizzard_Minimap Classic and Mainline. A supplied XML click script
        -- owns the change. Otherwise use the corresponding button's logic.
        do
            local colors = { sanctuary = { 0.41, 0.8, 0.94 }, arena = { 1, 0.1, 0.1 }, friendly = { 0.1, 1, 0.1 },
                hostile = { 1, 0.1, 0.1 }, contested = { 1, 0.7, 0 } }
            defs.Minimap_Update = function()
                local label = _G.MinimapZoneText
                local kind, _, faction = _G.C_PvP.GetZonePVPInfo()
                label:SetText(_G.GetMinimapZoneText())
                if colors[kind] then label:SetTextColor(unpack(colors[kind]))
                else label:SetTextColor(color("NORMAL_FONT_COLOR", 1, 0.82, 0):GetRGB()) end
                _G.Minimap_SetTooltip(kind, faction)
            end
            local function buttons()
                if era then return _G.MinimapZoomIn, _G.MinimapZoomOut end
                return _G.Minimap.ZoomIn, _G.Minimap.ZoomOut
            end
            local function updateZoom()
                local a, b = buttons()
                local m = _G.Minimap
                call(a, "SetEnabled", m:GetZoom() ~= m:GetZoomLevels() - 1)
                call(b, "SetEnabled", m:GetZoom() ~= 0)
            end
            local function zoom(delta)
                local m = _G.Minimap
                local n = math.min(m:GetZoomLevels() - 1, math.max(0, m:GetZoom() + delta))
                if n ~= m:GetZoom() then
                    _G.PlaySound(delta > 0 and _G.SOUNDKIT.IG_MINIMAP_ZOOM_IN or _G.SOUNDKIT.IG_MINIMAP_ZOOM_OUT)
                    m:SetZoom(n)
                end
                updateZoom()
            end
            for name, delta in pairs({ ZoomIn = 1, ZoomOut = -1 }) do
                defs["Minimap_" .. name] = function()
                    local a, b = buttons()
                    local button = delta > 0 and a or b
                    if call(button, "GetScript", "OnClick") then button:Click() else zoom(delta) end
                end
                if era then defs["Minimap_" .. name .. "Click"] = function() zoom(delta) end end
            end
            if era then
                defs.Minimap_OnEvent = function(self, event)
                    if event == "PLAYER_TARGET_CHANGED" then self:UpdateBlips()
                    elseif event == "MINIMAP_UPDATE_ZOOM" then updateZoom()
                    elseif event == "PLAYER_FLAGS_CHANGED" then _G.Minimap_Update() end
                end
            end
        end

        -- Blizzard_TimeManager: elapsed seconds come from the fake frame clock.
        do
            local function running(on)
                local button, ticker = _G.StopwatchPlayPauseButton, _G.StopwatchTicker
                button.playing = on
                ticker:SetScript("OnUpdate", on and _G.StopwatchTicker_OnUpdate or nil)
                button:SetNormalTexture(on and "Interface\\TimeManager\\PauseButton" or "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
            end
            defs.Stopwatch_IsPlaying = function() return _G.StopwatchPlayPauseButton.playing == true end
            defs.Stopwatch_Play = function()
                if _G.Stopwatch_IsPlaying() then return end
                local ticker = _G.StopwatchTicker
                ticker.timer = ticker.timer or 0
                running(true)
            end
            defs.Stopwatch_Pause = function() if _G.Stopwatch_IsPlaying() then running(false) end end
            defs.StopwatchTicker_Update = function()
                local time = _G.StopwatchTicker.timer
                local fmt = _G.STOPWATCH_TIME_UNIT
                _G.StopwatchTickerHour:SetFormattedText(fmt, math.min(math.floor(time / 3600), 99))
                _G.StopwatchTickerMinute:SetFormattedText(fmt, math.floor(time / 60) % 60)
                _G.StopwatchTickerSecond:SetFormattedText(fmt, math.floor(time) % 60)
            end
            defs.Stopwatch_Clear = function()
                _G.StopwatchTicker.timer, _G.StopwatchTicker.reverse = 0, false
                running(false)
                _G.StopwatchTicker_Update()
            end
            defs.Stopwatch_StartCountdown = function(h, m, s)
                local sec = (h or 0) * 3600 + (m or 0) * 60 + (s or 0)
                if sec == 0 then _G.Stopwatch_Toggle(); return end
                _G.StopwatchTicker.timer = math.max(0, math.min(sec, 99 * 3600 + 59 * 60 + 59))
                _G.StopwatchTicker_Update()
                _G.StopwatchTicker.reverse = sec > 0
                _G.StopwatchFrame:Show()
            end
            defs.Stopwatch_FinishCountdown = function()
                _G.Stopwatch_Clear()
                _G.PlaySound(_G.SOUNDKIT.ALARM_CLOCK_WARNING_3)
            end
            defs.StopwatchTicker_OnUpdate = function(ticker, elapsed)
                ticker.timer = ticker.timer + (ticker.reverse and -elapsed or elapsed)
                if ticker.reverse and ticker.timer <= 0 then _G.Stopwatch_FinishCountdown()
                else _G.StopwatchTicker_Update() end
            end
        end

        -- GameTime_Shared.lua and Blizzard_TimeManager/Classic.
        defs.GameTime_GetFormattedTime = function(hour, minute, ampm)
            if _G.GetCVarBool("timeMgrUseMilitaryTime") then return _G.TIMEMANAGER_TICKER_24HOUR:format(hour, minute) end
            local fmt = ampm and (hour >= 12 and _G.TIME_TWELVEHOURPM or _G.TIME_TWELVEHOURAM) or _G.TIMEMANAGER_TICKER_12HOUR
            return fmt:format((hour - 1) % 12 + 1, minute)
        end
        defs.GameTime_GetGameTime = function(ampm)
            local h, m = _G.GetGameTime()
            return _G.GameTime_GetFormattedTime(h, m, ampm), h, m
        end
        defs.GameTime_GetLocalTime = function(ampm)
            local h, m = tonumber(_G.date("%H")), tonumber(_G.date("%M"))
            return _G.GameTime_GetFormattedTime(h, m, ampm), h, m
        end
        defs.GameTime_UpdateTooltip = function()
            local tip = _G.GameTooltip
            tip:AddLine(_G.TIMEMANAGER_TOOLTIP_TITLE, 1, 1, 1)
            tip:AddDoubleLine(_G.TIMEMANAGER_TOOLTIP_REALMTIME, _G.GameTime_GetGameTime(true), 1, 0.82, 0, 1, 1, 1)
            tip:AddDoubleLine(_G.TIMEMANAGER_TOOLTIP_LOCALTIME, _G.GameTime_GetLocalTime(true), 1, 0.82, 0, 1, 1, 1)
        end
        if era then
            defs.TimeManagerClockButton_UpdateTooltip = function()
                local tip = _G.GameTooltip
                tip:ClearLines()
                if _G.TimeManagerClockButton.alarmFiring then
                    local message = _G.GetCVar("timeMgrAlarmMessage")
                    if message and message:find("%S") then tip:AddLine(message, 1, 1, 1, true); tip:AddLine(" ") end
                    tip:AddLine(_G.TIMEMANAGER_ALARM_TOOLTIP_TURN_OFF)
                else
                    _G.GameTime_UpdateTooltip()
                    tip:AddLine(" ")
                    tip:AddLine(_G.GAMETIME_TOOLTIP_TOGGLE_CLOCK)
                end
                tip:Show()
            end
        end

        -- MainMenuBarMicroButtons. Classic reflects panel state directly.
        -- Mainline delegates updates to individual button mixins. rawget: a census button without the method has nothing to update.
        local function updateMicro(name)
            local b = _G[name .. "MicroButton"]
            local fn = type(b) == "table" and rawget(b, "UpdateMicroButton")
            if type(fn) == "function" then fn(b) end
        end
        if era then
            defs.MainMenuMicroButton_SetNormal = function() _G.MainMenuMicroButton:SetButtonState("NORMAL") end
            defs.MicroButtonAlert_SetText = function(self, text) self.Text:SetText(text or "") end
            defs.UpdateMicroButtons = function()
                local function push(button, shown)
                    call(button, "SetButtonState", shown and "PUSHED" or "NORMAL", shown or nil)
                end
                local neutral = _G.UnitFactionGroup("player") == "Neutral" and "Neutral" or nil
                for _, key in ipairs({ "PVP", "Guild" }) do
                    local b = _G[key .. "MicroButton"]
                    if b then b.factionGroup = neutral end
                end
                for name, panel in pairs({ Character = "CharacterFrame", Spellbook = "SpellBookFrame", Talent = "PlayerTalentFrame",
                    Achievement = "AchievementFrame", QuestLog = "QuestLogFrame", PVP = "PVPParentFrame", LFG = "PVEFrame",
                    Collections = "CollectionsJournal", EJ = "EncounterJournal", WorldMap = "WorldMapFrame", Help = "HelpFrame" }) do
                    local b = _G[name .. "MicroButton"]
                    local shown = call(_G[panel], (name == "Help" or name == "QuestLog") and "IsVisible" or "IsShown")
                    if b and not shown and (name == "PVP" or name == "LFG") then
                        b:SetEnabled(_G.UnitLevel("player") >= (b.minLevel or 0) and not (name == "PVP" and neutral))
                    end
                    push(b, shown)
                end
                updateMicro("Socials"); updateMicro("Guild")
                push(_G.MainMenuMicroButton, call(_G.GameMenuFrame, "IsShown") or call(_G.KeyBindingFrame, "IsShown") or call(_G.MacroFrame, "IsShown"))
            end
            -- Vanilla/Blizzard_WorldMap.lua. The lock starts on and belongs to the title menu.
            local locked = true
            defs.WorldMapFrame_SaveOpacity = function() _G.SetCVar("worldMapOpacity", _G.OpacityFrameSlider:GetValue()) end
            defs.WorldMapTitleButton_OnClick = function(self, button)
                local opacity = _G.OpacityFrame
                if call(opacity, "IsShown") and opacity.saveOpacityFunc == _G.WorldMapFrame_SaveOpacity then
                    _G.WorldMapFrame_SaveOpacity()
                    opacity.saveOpacityFunc = nil
                    opacity:Hide()
                end
                if button == "RightButton" then
                    _G.MenuUtil.CreateContextMenu(self, function(_, root)
                        root:SetTag("MENU_WORLD_MAP_TITLE")
                        root:CreateButton(_G.LOCK_WINDOW, function() return locked end, function() locked = not locked end)
                        root:CreateButton(_G.CHANGE_OPACITY, _G.WorldMapTitleDropdown_ToggleOpacity)
                        root:CreateButton(_G.RESET, _G.WorldMapTitleDropdown_Reset)
                    end)
                end
            end
            defs.WorldMapTitleButton_OnDragStart = function()
                if locked then return end
                _G.WorldMapScreenAnchor:ClearAllPoints()
                _G.WorldMapFrame:ClearAllPoints()
                _G.WorldMapFrame:StartMoving()
            end
            defs.WorldMapTitleButton_OnDragStop = function()
                if locked then return end
                _G.WorldMapFrame:StopMovingOrSizing()
                local anchor = _G.WorldMapScreenAnchor
                anchor:StartMoving()
                anchor:SetPoint("TOPLEFT", _G.WorldMapFrame)
                anchor:StopMovingOrSizing()
            end
        else
            defs.UpdateMicroButtons = function()
                updateMicro("Store")
                if call(_G.MainMenuMicroButton, "IsEnabled") then updateMicro("MainMenu") end
                if _G.MICRO_BUTTONS_DISABLED then return end
                for _, name in ipairs({ "Character", "Profession", "PlayerSpells", "Spellbook", "Talent", "QuestLog", "Housing",
                    "Guild", "LFD", "Achievement", "Legacy", "EJ", "Collections" }) do
                    updateMicro(name)
                end
            end
        end

        -- LFGUtil and Blizzard_LFGVanilla_Listing. Existing activities on a
        -- listing survive level filtering even if the player has levelled up.
        defs.LFGUtil_GetFilteredActivities = function(category, group)
            local c = _G.C_LFGList
            local ids = c.GetAvailableActivities(category, group)
            if _G.GetCVarBool("disableSuggestedLevelActivityFilter") then return ids end
            local active, keep, level = c.GetActiveEntryInfo(), {}, _G.UnitLevel("player")
            for _, id in ipairs(active and active.activityIDs or {}) do keep[id] = true end
            for i = #ids, 1, -1 do
                local row = c.GetActivityInfoTable(ids[i])
                if not keep[ids[i]] and ((row.minLevelSuggestion or 0) > level or
                    ((row.maxLevelSuggestion or 0) > 0 and row.maxLevelSuggestion < level)) then table.remove(ids, i) end
            end
            return ids
        end
        defs.LFGListingCategorySelection_AddButton = function(owner, index, id)
            if #_G.LFGUtil_GetFilteredActivities(id) == 0 then return index end
            local buttons = owner.CategoryButtons
            if not buttons[index] then
                buttons[index] = _G.CreateFrame("Button", nil, owner, "LFGListingCategoryTemplate")
                buttons[index]:SetPoint("TOP", buttons[index - 1], "BOTTOM", 0, era and -8 or -4)
            end
            local button = buttons[index]
            button:SetText(_G.C_LFGList.GetLfgCategoryInfo(id).name)
            button.categoryID = id
            local texture = (_G.LFGLISTING_CATEGORY_TEXTURES or {})[id]
            local atlas = era and "groupfinder-button-" .. (texture or "questing") or texture or _G.LFGLISTING_CATEGORY_TEXTURE_DEFAULT
            if atlas then call(button.Icon, "SetAtlas", atlas) end
            button:Show()
            return index + 1
        end

        -- Blizzard_BNet/BnetShared and AccountUtil.
        defs.BNet_GetClientAtlas = function(prefix, client)
            if client and _G.C_Texture.GetAtlasInfo(prefix .. client) then return prefix .. client end
            return prefix .. "App"
        end
        defs.BNet_GetClientEmbeddedAtlas = function(client, width, height, x, y)
            local atlas = _G.BNet_GetClientAtlas("UI-ChatIcon-", client)
            return _G.CreateAtlasMarkup(atlas, width or 0, height or width or 0, x or 0, y or 0)
        end
        defs.BNet_GetClientEmbeddedTexture = function(file, w, h, width, height, x, y)
            return _G.CreateTextureMarkup(file, w, h, width or 0, height or width or 0, 0, 1, 0, 1, x or 0, y or 0)
        end
        defs.BNet_GetValidatedCharacterName = function(name, tag, client)
            if not name or name == "" or client == (_G.BNET_CLIENT_HEROES or "Hero") then return (tag or ""):match("^[^#]*") end
            return name
        end
        defs.UnitPopup_OpenMenu = function(which, data)
            return call(_G.UnitPopupManager, "OpenMenu", which, data)
        end
        -- Blizzard_AddOnList/AddonList.lua and SharedXML/TreeListDataProvider.lua.
        -- Use the source provider when present. The fallback only models the
        -- node operations the addon list uses and the visible row sequence.
        do
            local Node = {}
            function Node:GetData() return self.data end
            function Node:GetNodes() return self.nodes end
            function Node:GetParent() return self.parent end
            function Node:GetDepth() return self.parent and self.parent:GetDepth() + 1 or 0 end
            function Node:GetSize() return #self.nodes end
            function Node:SetCollapsed(value) self.collapsed = value end
            function Node:Insert(data)
                local child = setmetatable({ parent = self, data = data, nodes = {} }, { __index = Node })
                self.nodes[#self.nodes + 1] = child
                return child
            end
            local function fallback()
                local root = setmetatable({ nodes = {} }, { __index = Node })
                local p = _G.CreateDataProvider()
                function p:GetRootNode() return root end
                function p:GetChildrenNodes() return root.nodes end
                function p:Insert(data) return root:Insert(data) end
                function p:SetSortComparator(cmp)
                    local function sort(n)
                        table.sort(n.nodes, cmp)
                        for _, node in ipairs(n.nodes) do
                            self.collection[#self.collection + 1] = node
                            if not node.collapsed then sort(node) end
                        end
                    end
                    self.collection = {}
                    sort(root)
                end
                return p
            end
            defs.AddonList_Update = function()
                local f, api = _G.AddonList, _G.C_AddOns
                if not f or not f.ScrollBox then return end
                local filter = (call(f.SearchBox, "GetText") or ""):lower()
                local function matches(text) return text and text:lower():find(filter, 1, true) end
                local p = _G.CreateTreeDataProvider() or fallback()
                local groups, categories, pending = {}, {}, {}
                for i = 1, api.GetNumAddOns() do
                    local name, title, security = api.GetAddOnName(i), api.GetAddOnTitle(i), api.GetAddOnSecurity(i)
                    local group, category = api.GetAddOnMetadata(i, "Group") or name, api.GetAddOnMetadata(i, "Category")
                    if matches(title) or matches(group) or matches(category) then
                        if group == name then
                            if not category and security == "SECURE" then category = "Uncategorized" end
                            if category and not categories[category] then
                                categories[category] = p:Insert({ category = category })
                                categories[category]:SetCollapsed((_G.g_addonCategoriesCollapsed or {})[category])
                            end
                            groups[group] = (categories[category] or p):Insert({ addonIndex = i })
                        else pending[#pending + 1] = { group = group, index = i } end
                    end
                end
                for _, row in ipairs(pending) do (groups[row.group] or p):Insert({ addonIndex = row.index }) end
                p:SetSortComparator(function(a, b)
                    local x, y = a:GetData(), b:GetData()
                    if x.category and y.category then return x.category:lower() < y.category:lower() end
                    if x.addonIndex and y.addonIndex then return x.addonIndex < y.addonIndex end
                    return x.category ~= nil
                end)
                f.ScrollBox:SetDataProvider(p, _G.ScrollBoxConstants.RetainScrollPosition)
                if not _G.InGlue() then
                    f.shouldReload = f.startStatus ~= nil and not not _G.AddonList_HasAnyChanged()
                    call(f.OkayButton, "SetText", f.shouldReload and _G.RELOADUI or _G.OKAY)
                end
            end
        end

        -- Blizzard_AutoComplete. A single exact match hides the dropdown.
        do
            defs.AutoCompleteEditBox_SetAutoCompleteSource = function(edit, source, ...)
                edit.autoCompleteSource, edit.autoCompleteParams = source, { ... }
            end
            defs.AutoCompleteEditBox_SetCustomAutoCompleteFunction = function(edit, fn) edit.customAutoCompleteFunction = fn end
            defs.AutoComplete_GetSelectedIndex = function(box) return box.selectedIndex end
            defs.AutoComplete_SetSelectedIndex = function(box, i)
                box.selectedIndex = i
                for k = 1, 5 do call(_G["AutoCompleteButton" .. k], k == i and "LockHighlight" or "UnlockHighlight") end
            end
            defs.AutoComplete_HideIfAttachedTo = function(edit)
                local box = _G.AutoCompleteBox
                if box.parent ~= edit then return end
                if box.parentArrows then edit:SetAltArrowKeyMode(true) end
                box.parent, box.parentArrows = nil, nil
                box:Hide()
            end
            defs.AutoComplete_UpdateResults = function(box, rows, context)
                box.numResults = #rows > 5 and 4 or #rows
                for i = 1, 5 do
                    local b = _G["AutoCompleteButton" .. i]
                    if rows[i] then
                        b.nameInfo = rows[i]
                        local more = i == 5 and #rows > 5
                        b:SetText(more and _G.CONTINUED or _G.Ambiguate(rows[i].name, context or "all"))
                        b:SetEnabled(not more)
                    end
                    b:SetShown(rows[i] ~= nil)
                end
                box:SetShown(#rows > 0)
                if #rows > 0 then _G.AutoComplete_SetSelectedIndex(box, 1) end
            end
            defs.AutoComplete_Update = function(edit, text, pos)
                if not edit.autoCompleteSource or not edit.autoCompleteParams then return end
                if not text or text == "" or pos > #text then _G.AutoComplete_HideIfAttachedTo(edit); return end
                local box = _G.AutoCompleteBox
                if box.parent ~= edit then
                    box.parentArrows = edit:GetAltArrowKeyMode()
                    box:SetFrameStrata("TOOLTIP")
                    box:SetParent(edit)
                    box.parent = edit
                end
                edit:SetAltArrowKeyMode(false)
                local rows = edit.autoCompleteSource(text, 6, pos, true, unpack(edit.autoCompleteParams)) or {}
                if #rows == 1 and text == rows[1].name then rows = {} end
                local prefix = text:match("%-(.*)")
                if prefix then
                    for _, realm in ipairs(_G.C_AutoComplete.GetAutoCompleteRealms()) do
                        if realm:sub(1, #prefix):lower() == prefix:lower() then rows[#rows + 1] = { name = text .. realm:sub(#prefix + 1) } end
                    end
                end
                _G.AutoComplete_UpdateResults(box, rows, edit.autoCompleteContext)
            end
            defs.AutoCompleteEditBox_OnTextChanged = function(edit, userInput)
                if userInput and not edit.disallowAutoComplete then _G.AutoComplete_Update(edit, edit:GetText(), edit:GetUTF8CursorPosition()) end
                if (userInput and edit.disallowAutoComplete) or edit:GetText() == "" then _G.AutoComplete_HideIfAttachedTo(edit) end
            end
            defs.AutoCompleteButton_OnClick = function(button)
                local box = _G.AutoCompleteBox
                local edit, info = box.parent, button.nameInfo
                local name = _G.Ambiguate(info.name, "none")
                local value = (edit.command and edit.command .. " " or "") .. name .. (edit.addSpaceToAutoComplete and " " or "")
                box:Hide()
                if edit.customAutoCompleteFunction and edit.customAutoCompleteFunction(edit, value, info, name) then return end
                edit:SetText(value)
                edit:SetCursorPosition(#value)
            end
            defs.AutoCompleteEditBox_OnEnterPressed = function(edit)
                local box = _G.AutoCompleteBox
                local i = _G.AutoComplete_GetSelectedIndex(box)
                if not box:IsShown() or box.parent ~= edit or not i or i == 0 then return false end
                _G.AutoCompleteButton_OnClick(_G["AutoCompleteButton" .. i])
                return true
            end
        end
        -- Blizzard_HelpFrame/HelpFrame.lua
        defs.TicketStatusFrame_OnEvent = function(f, event, hasTicket, count, status, index)
            if event ~= "UPDATE_WEB_TICKET" then return end
            f.haveWebSurvey = false
            f.hasWebTicket = not not (hasTicket and status ~= _G.LE_TICKET_STATUS_OPEN)
            if not f.hasWebTicket then f:Hide(); return end
            local title = _G.TicketStatusTitleText
            if status == _G.LE_TICKET_STATUS_SURVEY then f.haveWebSurvey = true; title:SetText(_G.CHOSEN_FOR_GMSURVEY)
            elseif status == _G.LE_TICKET_STATUS_RESPONSE then f.haveResponse = true; title:SetText(_G.GM_RESPONSE_ALERT)
            elseif status == _G.LE_TICKET_STATUS_NMI then title:SetText(_G.TICKET_STATUS_NMI) end
            f:SetHeight(title:GetHeight() + 20)
            f.caseIndex = index
            f:Show()
        end

        -- TextToSpeechFrame.lua: offline speech requests are recorded by
        -- C_VoiceChat. Playback events release queued requests one at a time.
        do
            local queue, active, ticker, last, when = {}, false
            local function visible()
                local f = _G.FCF_GetCurrentFullScreenFrame and _G.FCF_GetCurrentFullScreenFrame() or _G.UIParent
                return f and f:IsShown()
            end
            defs.TextToSpeech_PlayNextQueuedMessage = function()
                if ticker then ticker:Cancel(); ticker = nil end
                local row = table.remove(queue, 1)
                if row then _G.TextToSpeech_Speak(row.text, row.voice) end
            end
            defs.TextToSpeech_StopAll = function()
                if ticker then ticker:Cancel(); ticker = nil end
                active, queue = false, {}
                _G.C_VoiceChat.StopSpeakingText()
            end
            defs.TextToSpeech_Speak = function(text, voice, neverQueue, overlap)
                local hidden = not visible()
                if (active or hidden) and not neverQueue then
                    queue[#queue + 1] = { text = text, voice = voice }
                    if hidden and not ticker then ticker = _G.C_Timer.NewTicker(1, function()
                        if visible() then _G.TextToSpeech_PlayNextQueuedMessage() end
                    end) end
                    return
                end
                active = true
                local settings = _G.C_TTSSettings
                _G.C_VoiceChat.SpeakText(voice.voiceID, text, settings.GetSpeechRate(), settings.GetSpeechVolume(), overlap)
            end
            defs.TextToSpeechFrame_OnEvent = function(frame, event)
                if event == "VOICE_CHAT_TTS_PLAYBACK_FINISHED" or event == "VOICE_CHAT_TTS_PLAYBACK_FAILED" then
                    active = false
                    _G.TextToSpeech_PlayNextQueuedMessage()
                end
            end
            defs.TextToSpeechFrame_IsEventNarrationEnabled = function(frame, event, ...)
                local kind = event:sub(10)
                if _G.C_TTSSettings.GetChatTypeEnabled(kind) then return true end
                if kind == "CHANNEL" or kind == "COMMUNITIES_CHANNEL" then
                    local get = _G.C_ChatInfo.GetChannelInfoFromIdentifier
                    local info = get(tostring(select(8, ...))) or get((select(9, ...)))
                    return info and _G.C_TTSSettings.GetChannelEnabled(info)
                end
            end
            defs.TextToSpeechFrame_MessageEventHandler = function(frame, event, ...)
                if not _G.GetCVarBool("textToSpeech") then return end
                frame.addMessageObserver = frame.addMessageObserver or _G.TextToSpeechFrame_AddMessageObserver
                if not _G.TextToSpeechFrame_IsEventNarrationEnabled(frame, event, ...) then return end
                local message, from = ...
                local kind, settings = event:sub(10), _G.C_TTSSettings
                local options = _G.Enum.TtsBoolSetting
                local name = _G.Ambiguate(from or "", "none")
                if not message or message == "" then return end
                local language, line = select(10, ...)
                if language and settings.ShouldOverrideMessage(language, message) then message = _G.UNKNOWN_LANG_TTS_MESSAGE end
                local mine = kind == "WHISPER_INFORM" or kind == "BN_WHISPER_INFORM" or name == _G.UnitName("player")
                if mine and not settings.GetSetting(options.NarrateMyMessages) then return end
                if kind == "GUILD_ACHIEVEMENT" or kind == "ACHIEVEMENT" or kind == "MONSTER_EMOTE" or kind == "RAID_BOSS_EMOTE" or kind == "RAID_BOSS_WHISPER" then
                    message = message:format(name)
                elseif kind ~= "TEXT_EMOTE" and kind ~= "LOOT" and kind ~= "CURRENCY" and kind ~= "MONEY" and name ~= ""
                    and settings.GetSetting(options.AddCharacterNameToSpeech) and not (line and _G.C_ChatInfo.IsChatLineCensored(line)) then
                    message = _G.CHAT_SAY_GET:format(name) .. message
                end
                if not _G.ChatTypeInfo[kind] or (last == message and when == _G.GetTime()) then return end
                last, when = message, _G.GetTime()
                local types = _G.Enum.TtsVoiceType
                local voice = _G.TextToSpeech_GetSelectedVoice(types.Standard)
                if kind == "SYSTEM" and settings.GetSetting(options.AlternateSystemVoice) then
                    voice = _G.TextToSpeech_GetSelectedVoice(types.Alternate) or voice
                end
                if voice then _G.TextToSpeech_Speak(message, voice) end
            end
        end

        if era then
            -- Blizzard_TradeSkillUI/Vanilla. Selection is indexed by visible rows.
            defs.TradeSkillFrame_SetSelection = function(id)
                local name, kind, _, expanded = _G.GetTradeSkillInfo(id)
                if not name then return end
                call(_G.TradeSkillHighlightFrame, "SetShown", kind ~= "header")
                if kind == "header" then
                    if expanded then _G.CollapseTradeSkillSubClass(id) else _G.ExpandTradeSkillSubClass(id) end
                    return
                end
                if _G.TradeSkillFrame then _G.TradeSkillFrame.selectedSkill = id end
                _G.SelectTradeSkill(id)
                local line, rank, max = _G.GetTradeSkillLine()
                call(_G.TradeSkillRankFrameSkillName, "SetText", line)
                call(_G.TradeSkillRankFrame, "SetMinMaxValues", 0, max)
                call(_G.TradeSkillRankFrame, "SetValue", rank)
                call(_G.TradeSkillRankFrameSkillRank, "SetText", rank .. "/" .. max)
                call(_G.TradeSkillSkillName, "SetText", name)
                local icon = _G.GetTradeSkillIcon(id)
                call(_G.TradeSkillSkillIcon, icon and "SetNormalTexture" or "ClearNormalTexture", icon)
                local can = true
                for i = 1, _G.GetTradeSkillNumReagents(id) do
                    local _, _, need, have = _G.GetTradeSkillReagentInfo(id, i)
                    if have < need then can = false end
                end
                call(_G.TradeSkillCreateButton, "SetEnabled", can)
                call(_G.TradeSkillCreateAllButton, "SetEnabled", can)
                call(_G.TradeSkillInputBox, "SetNumber", _G.GetTradeskillRepeatCount())
            end
        else
            -- Camelot/StatusTrackingBarConstants.lua
            defs.ShouldRestedXpBarDisplayWhenOverflowing = function() return true end
            -- Blizzard_GarrisonBase/GarrisonBaseUtils.lua
            defs["GameRulesUtil.GarrisonLandingPageAllowed"] = function() return not _G.PlayerIsTimerunning() end
            defs.ShowGarrisonLandingPage = function(kind)
                if not _G.GameRulesUtil.GarrisonLandingPageAllowed() then return end
                kind = kind or _G.C_Garrison.GetLandingPageGarrisonType()
                local page = _G.GarrisonLandingPage
                if kind == 0 or (page and page:IsShown() and page.garrTypeID == kind) then return end
                if not _G.GarrisonMissionFrame then _G.Garrison_LoadUI(); page = _G.GarrisonLandingPage end
                if not page then return end
                local t, f = _G.Enum.GarrisonType, _G.Enum.GarrisonFollowerType
                local title, follower
                if kind == t.Type_6_0_Garrison then
                    title, follower = _G.GARRISON_LANDING_PAGE_TITLE, f.FollowerType_6_0_GarrisonFollower
                    call(page.ShipFollowerList, "Initialize", f.FollowerType_6_0_Boat)
                elseif kind == t.Type_7_0_Garrison then title, follower = _G.ORDER_HALL_LANDING_PAGE_TITLE, f.FollowerType_7_0_GarrisonFollower
                elseif kind == t.Type_8_0_Garrison then title, follower = _G.GARRISON_TYPE_8_0_LANDING_PAGE_TITLE, f.FollowerType_8_0_GarrisonFollower
                elseif kind == t.Type_9_0_Garrison then
                    title, follower = _G.GARRISON_TYPE_9_0_LANDING_PAGE_TITLE, f.FollowerType_9_0_GarrisonFollower
                    local id = _G.C_Covenants.GetActiveCovenantID()
                    local covenant = id and id > 0 and _G.C_Covenants.GetCovenantData(id)
                    if covenant then title = covenant.name end
                else return end
                call(page.Report and page.Report.Title, "SetText", title)
                call(page.FollowerList, "Initialize", follower)
                page.garrTypeID = kind
                if page:IsShown() then call(page, "UpdateUIToGarrisonType") else _G.ShowUIPanel(page) end
            end

            -- Blizzard_PetBattleUI. Compare against the opposing active pet.
            defs.PetBattleUnitTooltip_Attach = function(tip, point, frame, rel, x, y)
                tip:SetParent(frame)
                tip:SetFrameStrata("TOOLTIP")
                tip:ClearAllPoints()
                tip:SetPoint(point, frame, rel, x, y)
            end
            defs.PetBattleUnitTooltip_UpdateForUnit = function(tip, owner, index)
                local c, types = _G.C_PetBattles, _G.Enum.BattlePetOwner
                tip.petOwner, tip.petIndex = owner, index
                if index > c.GetNumPets(owner) then tip:Hide(); return end
                tip:Show()
                local ally = owner == types.Ally
                local other = ally and types.Enemy or types.Ally
                local speed = c.GetSpeed(owner, index)
                local opponent = c.GetSpeed(other, c.GetActivePet(other))
                local faster = speed and opponent and speed > opponent or false
                local xp = ally and (c.GetLevel(owner, index) or 0) < (_G.MAX_PET_LEVEL or 25)
                call(tip.Name, "SetText", (c.GetName(owner, index)))
                call(tip.AttackAmount, "SetText", c.GetPower(owner, index))
                call(tip.SpeedAmount, "SetText", speed)
                call(tip.SpeedAdvantage, "SetShown", faster)
                call(tip.SpeedAdvantageIcon, "SetShown", faster)
                for _, key in ipairs({ "XPBar", "XPBG", "XPBorder", "XPText" }) do call(tip[key], "SetShown", xp) end
                call(tip.AbilitiesLabel, "SetShown", ally or c.IsPlayerNPC(owner))
                local height = 198 + (faster and 36 or 0) + (xp and 18 or 0)
                local n = c.GetNumAuras(owner, index)
                call(tip.Debuffs, "SetShown", n > 0)
                call(tip.Delimiter2, "SetShown", n > 0)
                tip:SetHeight(height + (n > 0 and 40 * n + 5 or 0))
            end
        end

        if not era then
            -- Camelot/FriendsFrame.lua. A recycled button loses the prior
            -- online status, game icon and favorite marker.
            defs.FriendsFrame_UpdateFriendButton = function(button, data)
                local id, kind = data.id, data.buttonType
                button.id, button.buttonType = id, kind
                local name, label, status, favorite, online
                if kind == (_G.FRIENDS_BUTTON_TYPE_WOW or 3) then
                    local info = _G.C_FriendList.GetFriendInfoByIndex(id)
                    if info then
                        name, online = info.name, info.connected
                        if online then
                            name = name .. ", " .. _G.FRIENDS_LEVEL_TEMPLATE:format(info.level, info.className)
                            label = info.area or _G.UNKNOWN
                            status = info.afk and _G.FRIENDS_TEXTURE_AFK or info.dnd and _G.FRIENDS_TEXTURE_DND or _G.FRIENDS_TEXTURE_ONLINE
                        end
                    end
                elseif kind == (_G.FRIENDS_BUTTON_TYPE_BNET or 2) then
                    local a = _G.C_BattleNet.GetFriendAccountInfo(id)
                    if a then
                        local g = a.gameAccountInfo
                        name, online, favorite = a.accountName, g.isOnline, a.isFavorite
                        label = g.richPresence or g.areaName
                        status = a.isAFK and _G.FRIENDS_TEXTURE_AFK or a.isDND and _G.FRIENDS_TEXTURE_DND or _G.FRIENDS_TEXTURE_ONLINE
                    end
                end
                call(button.gameIcon, "SetShown", online and kind == (_G.FRIENDS_BUTTON_TYPE_BNET or 2) or false)
                call(button.Favorite, "SetShown", favorite == true)
                if not name then button:Hide(); return end
                call(button.status, "SetTexture", online and status or _G.FRIENDS_TEXTURE_OFFLINE)
                call(button.name, "SetText", name)
                call(button.info, "SetText", online and label or _G.FRIENDS_LIST_OFFLINE)
                button:Show()
            end
            -- Blizzard_GuildControlUI. Only request server data after a selection.
            defs.GuildControlUI_Discord_HideAll = function(frame)
                call(_G.DiscordLinkFrame, "Hide")
                call(_G.DiscordUnlinkFrame, "Hide")
                for _, key in ipairs({ "channelDropdown", "channelButton", "serverDropdown", "channelListTitle", "noChannelsError" }) do
                    call(frame[key], "Hide")
                end
            end
            defs.GuildControlUI_Discord_Update = function(frame)
                local c, ui = _G.C_Discord, _G.GuildControlUI
                local linked, channel, server = c.GetGuildLinkStatus()
                _G.GuildControlUI_Discord_HideAll(frame)
                frame:Show()
                if not c.IsUserOAuthed() then
                    local row = _G.DiscordUnlinkFrame or _G.CreateFrame("Frame", "DiscordUnlinkFrame", frame, "DiscordUnlinkedTemplate")
                    call(row.unlinkedTitle, "SetText", _G.DISCORD_GUILD_NEED_TO_OAUTH)
                    row:Show()
                elseif linked then
                    local row = _G.DiscordLinkFrame or _G.CreateFrame("Frame", "DiscordLinkFrame", frame, "DiscordLinkedTemplate")
                    call(row.linkedTitle, "SetText", _G.DISCORD_GUILD_SERVER_CHANNEL_LINKED)
                    call(row.linkedServer, "SetText", _G.DISCORD_GUILD_LINKED_SERVER:format(server))
                    call(row.linkedChannel, "SetText", _G.DISCORD_GUILD_LINKED_CHANNEL:format(channel))
                    row:Show()
                else
                    call(frame.serverDropdown, "Show")
                    call(frame.serverDropdown, "SetupMenu", function(_, root)
                        for i = 1, c.GetNumDiscordServers() do
                            root:CreateRadio(c.GetServerName(i), function() return ui.selectedDiscordServer == i end, function()
                                ui.selectedDiscordServer = i
                                c.GetServerLinkableChannels(i)
                                _G.GuildControlUI_Discord_Update(frame)
                            end, i)
                        end
                        root:SetScrollMode(400)
                    end)
                    local id = ui.selectedDiscordServer
                    if not id or id == -1 then return end
                    local n, valid = c.GetNumDiscordChannels(id)
                    call(frame.channelDropdown, "Show")
                    call(frame.channelButton, "Show")
                    call(frame.channelListTitle, "Show")
                    call(frame.channelListTitle, "SetText", _G.DISCORD_VALID_SERVER_CHANNEL_LIST:format(c.GetServerName(id)))
                    call(frame.noChannelsError, "SetShown", valid and n == 0)
                    call(frame.channelDropdown, "SetupMenu", function(_, root)
                        for i = 1, n do
                            root:CreateRadio(c.GetDiscordChannelName(id, i), function() return ui.selectedDiscordChannel == i end,
                                function() ui.selectedDiscordChannel = i end, i)
                        end
                        root:SetScrollMode(400)
                    end)
                end
            end
        end

        -- Blizzard_ChatFrame/ChatConfigFrame, TextToSpeechFrame and VoiceChatTranscriptionFrame.
        defs.ChatConfigFrame_PlayCheckboxSound = function(on)
            local kit = _G.SOUNDKIT
            _G.PlaySound(on and kit.IG_MAINMENU_OPTION_CHECKBOX_ON or kit.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        end
        defs.ChatConfigChannelSettings_SwapChannelsByIndex = function(a, b)
            local info, first, second = _G.ChatTypeInfo, "CHANNEL" .. a, "CHANNEL" .. b
            info[first], info[second] = info[second], info[first]
            _G.C_ChatInfo.SwapChatChannelsByChannelIndex(a, b)
            if _G.ChatConfigChannelSettings_UpdateCheckboxes then _G.ChatConfigChannelSettings_UpdateCheckboxes() end
        end
        defs.TextToSpeech_GetSelectedVoice = function(kind)
            local voices, id = _G.C_VoiceChat.GetTtsVoices(), _G.C_TTSSettings.GetVoiceOptionID(kind)
            for _, v in ipairs(voices) do if v.voiceID == id then return v end end
            return voices[1]
        end
        do
            local function chatType(channel)
                local types = _G.Enum.ChatChannelType
                if channel.channelType == types.PublicParty then return "INSTANCE_CHAT" end
                if channel.channelType == types.PrivateParty or (types.DiscordParty and channel.channelType == types.DiscordParty) then
                    return _G.IsInRaid() and "RAID" or "PARTY"
                end
                if channel.channelType == types.Communities then
                    local stream = _G.C_Club.GetStreamInfo(channel.clubId, channel.streamId)
                    if not stream then return end
                    if stream.streamType == _G.Enum.ClubStreamType.Guild then return "GUILD" end
                    if stream.streamType == _G.Enum.ClubStreamType.Officer then return "OFFICER" end
                    return "COMMUNITIES_CHANNEL"
                end
            end
            defs.Voice_GetVoiceChannelNotificationColor = function(id)
                local c = _G.C_VoiceChat.GetChannel(id)
                if c and c.channelType == _G.Enum.ChatChannelType.Communities and _G.ChatFrameUtil.GetCommunitiesChannelColor then
                    return _G.ChatFrameUtil.GetCommunitiesChannelColor(c.clubId, c.streamId)
                end
                local info = c and _G.ChatTypeInfo[chatType(c)] or _G.DEFAULT_CHAT_CHANNEL_COLOR
                if info then return info.r, info.g, info.b end
            end
            defs.VoiceTranscription_GetChatTypeAndInfo = function()
                local v = _G.C_VoiceChat
                local kind = chatType(v.GetChannel(v.GetActiveChannelID()) or {}) or "PARTY"
                return kind, _G.ChatTypeInfo[kind]
            end
        end
        defs.VoiceTranscriptionFrame_UpdateVoiceTab = function(frame)
            local _, c = _G.VoiceTranscription_GetChatTypeAndInfo()
            frame.Tab.selectedColorTable = { r = c.r, g = c.g, b = c.b }
            frame.Tab.sizePadding = 12
            _G.FCFTab_UpdateColors(frame.Tab, not frame.isDocked or frame == _G.FCFDock_GetSelectedWindow(_G.GENERAL_CHAT_DOCK))
            if _G.C_VoiceChat.IsSpeakForMeActive() then
                frame.editBox:SetChatType("VOICE_TEXT")
                frame.editBox:SetStickyType("VOICE_TEXT")
            end
        end
        defs.VoiceTranscriptionFrame_UpdateEditBox = function(frame)
            local box = frame.editBox
            local muted, speak = _G.C_VoiceChat.IsMuted(), _G.C_VoiceChat.IsSpeakForMeActive()
            if muted or speak then
                box.prompt:SetText(muted and _G.VOICE_TRANSCRIPTION_MUTED or _G.REMOTE_TEXT_TO_SPEECH)
                local c = muted and color("RED_FONT_COLOR", 1, 0.1, 0.1) or color("WHITE_FONT_COLOR", 1, 1, 1)
                box.prompt:SetTextColor(c.r, c.g, c.b)
            else box.prompt:SetText("") end
            box.disableActivate = muted or not speak
            if not speak then box:Hide() end
        end
        defs.VoiceTranscriptionFrame_UpdateVisibility = function(frame)
            local id, v = frame:GetID(), _G.C_VoiceChat
            local discord = not era and v.GetActiveVoiceProviderID() == _G.Enum.VoiceProviderID.Discord
            local show = not discord and ((_G.GetCVarBool("speechToText") and frame.isTranscribing) or v.IsSpeakForMeActive())
            local shown, _, docked = select(7, _G.GetChatWindowInfo(id))
            if show then
                if shown or docked then return end
                _G.FCF_DockFrame(frame, id)
                _G.SetChatWindowDocked(id, id)
            else
                if frame.minimized then _G.FCF_MaximizeFrame(frame); shown = true end
                if docked then _G.FCF_UnDockFrame(frame); _G.SetChatWindowDocked(id, nil); shown = true end
                if not shown then return end
                _G.SetChatWindowShown(id, false)
                if frame.editBox and _G.LAST_ACTIVE_CHAT_EDIT_BOX == frame.editBox then _G.ChatFrameUtil.SetLastActiveWindow(_G.DEFAULT_CHAT_FRAME.editBox) end
            end
            _G.FloatingChatFrame_Update(id)
            _G.FCF_DockUpdate()
        end

        if era then
            -- Blizzard_ReadyCheck/Classic and Blizzard_GroupFinder/Classic/PVPHelper.
            defs.ShowReadyCheck = function(initiator)
                _G.ReadyCheckFrame.initiator = initiator
                if not initiator then return end
                _G.ReadyCheckFrame:Show()
                if _G.UnitIsUnit("player", initiator) then _G.ReadyCheckListenerFrame:Hide(); return end
                _G.SetPortraitTexture(_G.ReadyCheckPortrait, initiator)
                local id = select(3, _G.GetInstanceInfo())
                if not id or id == 0 then id = _G.UnitInRaid("player") and _G.GetRaidDifficultyID() or _G.GetDungeonDifficultyID() end
                local message = _G.READY_CHECK_MESSAGE
                if id then
                    local name, _, _, _, _, _, toggle = _G.GetDifficultyInfo(id)
                    if toggle and toggle > 0 then message = message .. "\n" .. _G.RAID_DIFFICULTY .. ": " .. name end
                end
                _G.ReadyCheckFrameText:SetFormattedText(message, initiator)
                _G.ReadyCheckListenerFrame:Show()
            end
            defs.PVPReadyDialog_Display = function(frame, index, name)
                local d = _G.PVPReadyDialog
                d.activeIndex = index
                call(d.text, "SetFormattedText", _G.CONFIRM_BATTLEFIELD_ENTRY, name, nil)
                frame:SetSize(frame:GetWidth(), (frame.windowHeightOffset or 0) + (call(d.text, "GetHeight") or 0) + (call(d.SubText, "GetHeight") or 0))
                _G.PlaySound(_G.SOUNDKIT.PVP_THROUGH_QUEUE)
                _G.StaticPopupSpecial_Show(d)
                _G.FlashClientIcon()
            end
        else
            -- Camelot/FriendsFrame.lua and Mainline/LFGUtil.lua. The invite
            -- APIs record intent on the offline Battle.net account only.
            defs.FriendsFrame_GetFormattedCharacterName = function(name, tag, client, season)
                local text = _G.BNet_GetValidatedCharacterName(name, tag, client)
                if season then return _G.CreateAtlasMarkup("timerunning-glues-icon", 12, 12) .. text end
                return text
            end
            defs.GetDisplayedInviteType = function(guid)
                if _G.IsInGroup() then
                    return (_G.UnitIsGroupLeader("player") or _G.UnitIsGroupAssistant("player")) and "INVITE" or "SUGGEST_INVITE"
                end
                if guid then
                    local group, solo = _G.C_SocialQueue.GetGroupForPlayer(guid)
                    if group and (not solo or not _G.WillAcceptInviteRemoveQueues()) then return "REQUEST_INVITE" end
                end
                return "INVITE"
            end
            defs.FriendsFrame_InviteOrRequestToJoin = function(guid, id)
                local kind = _G.GetDisplayedInviteType(guid)
                if kind == "SUGGEST_INVITE" and _G.C_PartyInfo.IsPartyFull() then
                    _G.ChatFrameUtil.DisplaySystemMessageInPrimary(_G.ERR_GROUP_FULL)
                    return
                end
                if kind == "REQUEST_INVITE" then _G.BNRequestInviteFriend(id)
                elseif kind == "INVITE" or kind == "SUGGEST_INVITE" then _G.C_BattleNet.InviteFriend(id) end
                call(_G.HelpTip, "Acknowledge", _G.FriendsFrame, _G.CROSS_FACTION_INVITE_HELPTIP)
            end
            defs.FriendsFrame_GetInviteRestriction = function(index)
                local bnet, project, reason = _G.C_BattleNet, _G.WOW_PROJECT_ID, 0
                for i = 1, bnet.GetFriendNumGameAccounts(index) do
                    local g = bnet.GetFriendGameAccountInfo(index, i)
                    if g.clientProgram ~= (_G.BNET_CLIENT_WOW or "WoW") then reason = math.max(reason, 1)
                    elseif g.wowProjectID ~= project then
                        reason = math.max(reason, g.wowProjectID == _G.WOW_PROJECT_CLASSIC and 8 or g.wowProjectID == _G.WOW_PROJECT_MAINLINE and 7 or 6)
                    elseif g.factionName ~= _G.UnitFactionGroup("player") and (_G.C_QuestSession.Exists() or not _G.C_PartyInfo.CanFormCrossFactionParties()) then
                        reason = math.max(reason, _G.C_QuestSession.Exists() and 12 or 3)
                    elseif not g.hasRealmInfo then reason = math.max(reason, 5)
                    elseif project == _G.WOW_PROJECT_CLASSIC and g.realmID ~= _G.GetRealmID() then reason = math.max(reason, 4)
                    elseif not g.isInCurrentRegion then reason = 11
                    else
                        local modes = _G.Enum.GameMode
                        local mode = g.classID == 14 and modes.Plunderstorm or g.classID == 15 and modes.WoWHack or modes.Standard
                        if mode == (_G.C_GameRules.GetActiveGameMode() or modes.Standard) then return 9 end
                        reason = 13
                    end
                end
                return reason
            end
            defs.FriendsFrame_CheckBattlenetStatus = function()
                local f = _G.FriendsFrameBattlenetFrame
                if not f then return end
                call(f.ContactsMenuButton, "Refresh")
                if not _G.BNFeaturesEnabled() then return end
                local online = _G.BNConnected()
                local tag = select(2, _G.BNGetInfo())
                if online then
                    call(f.BroadcastFrame, "UpdateBroadcast")
                    if tag then call(f.Tag, "SetText", (tag:gsub("(#.*)", "|cff416380%1|r"))); call(f.Tag, "Show") end
                    call(f.UnavailableInfoFrame, "Hide")
                else
                    _G.FriendsFrameBattlenetFrame_HideSubFrames()
                    call(f.Tag, "Hide")
                end
                f:SetShown(not online or tag ~= nil)
                call(f.UnavailableLabel, "SetShown", not online)
                call(f.UnavailableInfoButton, "SetShown", not online)
                if call(_G.FriendsFrame.IgnoreListWindow, "IsShown") then _G.IgnoreList_Update() end
                _G.FriendsList_Update()
            end
            -- CompactRaidFrameManager_GetSettingBeforeLoad and the settings cache.
            local settings = { Managed = true, DisplayPets = false, PvpDisplayPets = false, DisplayMainTankAndAssist = true, IsShown = true }
            defs.CompactRaidFrameManager_GetSetting = function(key) return settings[key] end
            defs.CompactRaidFrameManager_SetSetting = function(key, value) settings[key] = value end
        end

        -- Blizzard_StaticPopup/StaticPopup.lua and SharedDialogDefs.lua.
        -- Reuse the dialog pool's click, escape and multiple-instance rules.
        do
            local special = {}
            if env.st then env.st.specialPopups = special end
            defs.StaticPopup_ResizeShownDialogs = function()
                _G.StaticPopup_ForEachShownDialog(function(d) if type(d.Resize) == "function" then d:Resize(d.which) end end)
            end
            defs.StaticPopup_StandardNonEmptyTextHandler = function(edit)
                local text = edit:GetText()
                edit:GetParent():GetButton1():SetEnabled(text ~= nil and text:find("%S") ~= nil)
            end
            defs.StaticPopup_StandardEditBoxOnEscapePressed = function(edit) edit:GetParent():Hide() end
            defs.StaticPopupSpecial_Hide = function(frame)
                if not frame.special then return end
                frame:Hide()
                for i, other in ipairs(special) do if other == frame then table.remove(special, i); break end end
            end
            defs.StaticPopup_HideExclusive = function()
                local active
                _G.StaticPopup_ForEachShownDialog(function(d) if not active and d.exclusive then active = d end end)
                if not active then return end
                if active.special then _G.StaticPopupSpecial_Hide(active); return end
                local info = _G.StaticPopupDialogs[active.which]
                active:Hide()
                if info and info.OnCancel then info.OnCancel(active, active.data, "override") end
            end
            defs.StaticPopupSpecial_Show = function(frame)
                frame.special = true
                if frame.exclusive then _G.StaticPopup_HideExclusive() end
                for i = #special, 1, -1 do
                    if special[i] == frame or not special[i]:IsShown() then table.remove(special, i) end
                end
                special[#special + 1] = frame
                _G.StaticPopup_SetUpPosition(frame)
                frame:Show()
            end
            defs.StaticPopupSpecial_Toggle = function(frame)
                if frame:IsShown() then _G.StaticPopupSpecial_Hide(frame) else _G.StaticPopupSpecial_Show(frame) end
            end
            defs.StaticPopup_IsCustomGenericConfirmationShown = function(key)
                local found = false
                _G.StaticPopup_ForEachShownDialog(function(d) if d.which == "GENERIC_CONFIRMATION" and d.data and d.data.referenceKey == key then found = true end end)
                return found
            end
            local function genericConfirmation()
                return {
                    text = "", button1 = "", button2 = "", timeout = 0, multiple = 1, hideOnEscape = 1, whileDead = 1, wide = 1,
                    OnShow = function(d, row)
                        d:SetFormattedText(row.text, row.text_arg1, row.text_arg2)
                        d:GetButton1():SetText(row.acceptText or _G.YES)
                        d:GetButton2():SetText(row.cancelText or _G.NO)
                        if row.showAlert and d.AlertIcon then d.AlertIcon:Show() end
                    end,
                    OnAccept = function(_, row) row.callback() end,
                    OnCancel = function(_, row) if row and row.cancelCallback then row.cancelCallback() end end,
                }
            end
            if env.st then env.st.genericConfirmation = genericConfirmation end
            defs.StaticPopup_ShowCustomGenericConfirmation = function(data, inserted)
                local dialogs = _G.StaticPopupDialogs
                -- Replace only the census callback placeholders. Keep a real definition.
                local existing = dialogs.GENERIC_CONFIRMATION
                local placeholder = env.st.generated["StaticPopupDialogs.GENERIC_CONFIRMATION.OnShow"]
                if not existing or existing.OnShow == placeholder then
                    dialogs.GENERIC_CONFIRMATION = genericConfirmation()
                end
                _G.StaticPopup_Show("GENERIC_CONFIRMATION", nil, nil, data, inserted)
            end
            defs.StaticPopup_ShowGenericConfirmation = function(text, callback, inserted)
                _G.StaticPopup_ShowCustomGenericConfirmation({ text = text, callback = callback }, inserted)
            end
        end

        -- Blizzard_ChatFrameBase/Shared/ChatFrame.lua and Classic/Mainline/FloatingChatFrame.lua.
        -- The character owns saved subscriptions and dock indices. Frames hold the live lists.
        do
            local function frame(i) return _G["ChatFrame" .. i] end
            defs.FCF_GetChatFrameByID = frame
            defs.FCF_GetCurrentChatFrame = function()
                if _G.CURRENT_CHAT_FRAME_ID then return frame(_G.CURRENT_CHAT_FRAME_ID) end
            end
            defs.FCF_GetChatWindowInfo = function(i)
                local size = era and 14 or 18
                if i > 10 then
                    local f, tab, bg = frame(i), _G["ChatFrame"..i.."Tab"], _G["ChatFrame"..i.."Background"]
                    if not (f and tab and bg) then return "", size, 0, 0, 0, 0 end
                    local r, g, b, a = bg:GetVertexColor()
                    return tab:GetText(), select(2, f:GetFont()), r, g, b, a, f:IsShown(), f.isLocked, f.isDocked, f.isUninteractable
                end
                local name, font, r, g, b, a, shown, locked, docked, mute = _G.GetChatWindowInfo(i)
                return name, font == 0 and size or font, r, g, b, a, shown, locked, docked, mute
            end
            local function active(i)
                local shown = select(7, defs.FCF_GetChatWindowInfo(i))
                if shown then return true end
                local f = frame(i)
                return f and f.isDocked
            end
            -- Shared/FloatingChatFrame.lua reserves a prefix even when some slots are hidden.
            defs.FCF_IsChatWindowIndexActive = active
            defs.FCF_IsChatWindowIndexReserved = function(i) return i <= _G.C_ChatInfo.GetNumReservedChatWindows() end
            defs.FCF_IterateActiveChatWindows = function(callback)
                for i = 1, 10 do if active(i) and callback(frame(i), i) then break end end
            end
            defs.FCF_GetNextOpenChatWindowIndex = function()
                for i = _G.C_ChatInfo.GetNumReservedChatWindows() + 1, 10 do
                    if not active(i) then return i end
                end
                return nil
            end
            defs.FCF_CanOpenNewWindow = function() return defs.FCF_GetNextOpenChatWindowIndex() ~= nil end
            defs.FCF_GetNumActiveChatFrames = function()
                local n = 0
                for i = 1, 10 do if active(i) then n = n + 1 end end
                return n
            end
            defs.ChatFrame_RemoveChannel = function(f, channel)
                for i, value in pairs(f.channelList or {}) do
                    if value:upper() == channel:upper() then
                        f.channelList[i] = nil
                        if f.zoneChannelList then f.zoneChannelList[i] = nil end
                    end
                end
                local id = _G.GetChannelName(channel)
                _G.RemoveChatWindowChannel(f:GetID(), channel)
                return id
            end
            defs.ChatFrame_RemoveAllChannels = function(f)
                local list = { _G.GetChatWindowChannels(f:GetID()) }
                for i = 1, #list, 2 do _G.RemoveChatWindowChannel(f:GetID(), list[i]) end
                f.channelList, f.zoneChannelList = {}, {}
            end
            defs.ChatFrame_AddMessageGroup = function(f, group)
                local events = _G.ChatTypeGroup and _G.ChatTypeGroup[group]
                if not events and not (_G.ChatTypeInfo and _G.ChatTypeInfo[group]) then return end
                f.messageTypeList = f.messageTypeList or {}
                table.insert(f.messageTypeList, group)
                for _, event in pairs(events or { "CHAT_MSG_" .. group }) do f:RegisterEvent(event) end
                _G.AddChatWindowMessages(f:GetID(), group)
            end
            defs.ChatFrame_RemoveMessageGroup = function(f, group)
                for i, value in pairs(f.messageTypeList or {}) do
                    if value:upper() == group:upper() then f.messageTypeList[i] = nil end
                end
                local events = _G.ChatTypeGroup and _G.ChatTypeGroup[group]
                for _, event in pairs(events or { "CHAT_MSG_" .. group }) do f:UnregisterEvent(event) end
                _G.RemoveChatWindowMessages(f:GetID(), group)
            end
            defs.ChatFrame_RemoveAllMessageGroups = function(f)
                for _, group in ipairs({ _G.GetChatWindowMessages(f:GetID()) }) do
                    defs.ChatFrame_RemoveMessageGroup(f, group)
                end
                f.messageTypeList = {}
            end
            defs.FCF_SetLocked = function(f, locked)
                f.isLocked = locked
                _G.SetChatWindowLocked(f:GetID(), locked)
            end
            defs.FCF_SelectDockFrame = function(f)
                _G.SELECTED_DOCK_FRAME, _G.SELECTED_CHAT_FRAME = f, f
                _G.GENERAL_CHAT_DOCK.selected = f
            end
            defs.FCFDock_GetSelectedWindow = function(dock) return dock.selected end
            defs.IsVoiceTranscription = function(frame) return frame == _G.ChatFrame3 end
            local function dockIndex(i) return (select(9, _G.GetChatWindowInfo(i))) end
            local function shift(index, delta)
                for i = 1, 10 do
                    local at = dockIndex(i)
                    if at and at >= index then _G.SetChatWindowDocked(i, at + delta) end
                end
            end
            defs.FCF_DockFrame = function(f, index, selected)
                if f.isDocked or dockIndex(f:GetID()) then return end
                if not index then
                    index = 1
                    for i = 1, 10 do if dockIndex(i) then index = index + 1 end end
                end
                shift(index, 1)
                f.isDocked = 1
                _G.SetChatWindowDocked(f:GetID(), index)
                if selected then defs.FCF_SelectDockFrame(f) end
                defs.FCF_SetLocked(f, true)
            end
            defs.FCF_UnDockFrame = function(f)
                if f == _G.DEFAULT_CHAT_FRAME then return end
                local index = dockIndex(f:GetID())
                f.isDocked = nil
                _G.SetChatWindowDocked(f:GetID(), nil)
                if index then shift(index + 1, -1) end
                if f == _G.SELECTED_CHAT_FRAME then defs.FCF_SelectDockFrame(_G.DEFAULT_CHAT_FRAME) end
            end
            defs.FCF_FlagMinimizedPositionReset = function(f)
                if f.minFrame then f.minFrame.resetPosition = true end
            end
            local function clear(f)
                defs.ChatFrame_RemoveAllMessageGroups(f)
                defs.ChatFrame_RemoveAllChannels(f)
                f.privateMessageList, f.excludePrivateMessageList = nil, nil
            end
            defs.FCF_Close = function(f, fallback)
                f = fallback or f or defs.FCF_GetCurrentChatFrame()
                if not f or f == _G.DEFAULT_CHAT_FRAME then return end
                defs.FCF_UnDockFrame(f)
                f:Hide()
                call(_G["ChatFrame"..f:GetID().."Tab"], "Hide")
                defs.FCF_FlagMinimizedPositionReset(f)
                _G.SetChatWindowShown(f:GetID(), false)
                clear(f)
            end
            defs.FCF_OpenNewWindow = function(name, noDefaultChannels)
                local first = era and 4 or _G.C_ChatInfo.GetNumReservedChatWindows() + 1
                for i = first, 10 do
                    if not active(i) or (era and i == 10) then
                        local f, tab = frame(i), _G["ChatFrame"..i.."Tab"]
                        if not name or name == "" then name = string.format(_G.CHAT_NAME_TEMPLATE or "Chat %d", i) end
                        _G.SetChatWindowName(i, name)
                        call(tab, "SetText", name)
                        _G.SetChatWindowColor(i, 0, 0, 0)
                        _G.SetChatWindowAlpha(i, .25)
                        defs.FCF_SetLocked(f, false)
                        f:Clear()
                        clear(f)
                        if not noDefaultChannels then
                            for _, group in ipairs({ "SAY", "YELL", "GUILD", "WHISPER", "BN_WHISPER", "PARTY", "PARTY_LEADER", "CHANNEL" }) do
                                defs.ChatFrame_AddMessageGroup(f, group)
                            end
                        end
                        f:Show()
                        call(tab, "Show")
                        _G.SetChatWindowShown(i, true)
                        defs.FCF_DockFrame(f, nil, true)
                        return f, i
                    end
                end
            end
        end

        -- ChatConfigFrame.lua: group members are CHAT_MSG_ event names.
        defs.ToggleChatColorNamesByClassGroup = function(on, group)
            local events = _G.ChatTypeGroup and _G.ChatTypeGroup[group]
            if not events then _G.SetChatColorNameByClass(group, on); return end
            for _, name in pairs(events) do _G.SetChatColorNameByClass(name:sub(10), on) end
        end
        if era then
            -- Classic EditModePresetLayouts and UIParentPanelManagerOverrides. Census frames
            -- lack the Edit Mode mixins. Use explicit methods when present, then systemInfo.
            local function method(f, key)
                local fn = f and rawget(f, key)
                if type(fn) == "function" then return fn end
            end
            local function default(f, fallback)
                local check = method(f, "IsInDefaultPosition")
                if check then return check(f) end
                local info = rawget(f, "systemInfo")
                if info then return info.isInDefaultPosition end
                return fallback
            end
            local function edge(horizontal, ...)
                for i = 1, select("#", ...) do
                    local f = select(i, ...)
                    local ready = method(f, "IsInitialized")
                    if f and f:IsVisible() and (not ready or ready(f)) and default(f, true) then
                        local _, _, _, x, y = f:GetPoint()
                        if x and y then
                            if horizontal then return math.abs(x) + f:GetWidth() end
                            return math.abs(y) + f:GetHeight()
                        end
                    end
                end
                return 0
            end
            defs["EditModeUtil.GetBottomActionBarHeight"] = function()
                return edge(false, _G.MainMenuBarVehicleLeaveButton, _G.PossessActionBar, _G.PetActionBar, _G.StanceBar,
                    _G.OverrideActionBar, _G.MultiBarBottomRight, _G.MultiBarBottomLeft, _G.MainActionBar)
            end
            defs["EditModeUtil.GetRightActionBarWidth"] = function() return edge(true, _G.MultiBarLeft, _G.MultiBarRight) end
            defs["EditModeUtil.GetRightContainerAnchor"] = function()
                return _G.AnchorUtil.CreateAnchor("TOPRIGHT", _G.UIParent, "TOPRIGHT", -5 - _G.EditModeUtil:GetRightActionBarWidth(), _G.RIGHT_CONTAINER_OFFSET_Y)
            end
            local function managed(f, bar)
                if not f or not f:IsShown() or not default(f, false) then return false end
                local check = bar and method(f, "IsSystemSettingDefault")
                if not check then return true end
                local k = _G.Enum.EditModeActionBarSetting
                return check(f, k.Orientation) and check(f, k.NumRows) and check(f, k.IconSize)
            end
            local function layout(container)
                local child = container.BottomManagedLayoutContainer
                for _, f in ipairs({container, child}) do
                    local update = method(f, "Layout")
                    if update then update(f) end
                end
                return child
            end
            defs.UIParent_ManageFramePositions = function()
                local status = _G.StatusTrackingBarManager
                if not status then return end
                local update = method(status, "UpdateBarVisuals")
                if update then update(status) end
                local base = managed(_G.SecondaryStatusTrackingBarContainer) and 15 or managed(_G.MainStatusTrackingBarContainer) and 5 or 0
                local left = base
                local function place(f, x, y, gap, right, art)
                    if not managed(f, art or f == _G.MultiBarBottomLeft or f == _G.MultiBarBottomRight) then return end
                    local dragging = method(f, "IsEditModeDragging")
                    local selection = rawget(f, "Selection")
                    if not (dragging and dragging(f) or not dragging and selection and selection.IsDragging and selection:IsDragging()) then
                        local offset = right and base or left
                        if not gap then offset = math.min(28, math.max(0, left - 30)) end
                        f:ClearAllPoints()
                        local manager = _G.EditModeManagerFrame
                        local anchor = method(manager, "SetToLayoutAnchor")
                        local active = method(manager, "GetActiveLayoutInfo")
                        if anchor and (not active or active(manager)) then anchor(manager, f, 0, offset)
                        else f:SetPoint(f == _G.MultiBarBottomLeft and "BOTTOMRIGHT" or "BOTTOMLEFT",
                            _G.UIParent, gap and "BOTTOM" or "BOTTOMLEFT", x, y + offset) end
                        if art and method(f, "SetBackgroundArtShown") and method(f, "ShouldShowBackgroundArt") then
                            f:SetBackgroundArtShown(left == base and f:ShouldShowBackgroundArt())
                        end
                    end
                    if gap and not right then left = left + f:GetHeight() + gap end
                end
                place(_G.MultiBarBottomLeft, _G.BOTTOM_ACTION_BAR_DEFAULT_OFFSET_X, _G.BOTTOM_ACTION_BAR_DEFAULT_OFFSET_Y, 8)
                place(_G.MultiBarBottomRight, -_G.BOTTOM_ACTION_BAR_DEFAULT_OFFSET_X, _G.BOTTOM_ACTION_BAR_DEFAULT_OFFSET_Y, 8, true)
                place(_G.StanceBar, _G.SMALL_ACTION_BAR_DEFAULT_OFFSET_X, _G.SMALL_ACTION_BAR_DEFAULT_OFFSET_Y, 10, false, true)
                place(_G.PetActionBar, _G.PET_ACTION_BAR_DEFAULT_OFFSET_X, _G.PET_ACTION_BAR_DEFAULT_OFFSET_Y, 10, false, true)
                place(_G.PossessActionBar, _G.SMALL_ACTION_BAR_DEFAULT_OFFSET_X, _G.SMALL_ACTION_BAR_DEFAULT_OFFSET_Y, 10, false, true)
                place(_G.MainMenuBarVehicleLeaveButton, _G.SMALL_ACTION_BAR_DEFAULT_OFFSET_X, _G.SMALL_ACTION_BAR_DEFAULT_OFFSET_Y, 10)
                place(_G.ChatFrame1, 35, 110)
                local height = _G.EditModeUtil:GetBottomActionBarHeight() + _G.C_GameRules.GetGameRuleAsFloat(_G.Enum.GameRule.CustomActionbarOverlayHeightOffset)
                local bottom, right = _G.UIParentBottomManagedFrameContainer, _G.UIParentRightManagedFrameContainer
                bottom.fixedWidth = 573
                bottom:ClearAllPoints()
                bottom:SetPoint("BOTTOM", _G.UIParent, "BOTTOM", 0, height > 0 and height + _G.BOTTOM_FRAME_CONTAINER_MARGIN or _G.MAIN_ACTION_BAR_DEFAULT_OFFSET_Y)
                local child = layout(bottom)
                if child then child:SetShown(child:GetWidth() > 0 and child:GetHeight() > 0) end
                right.fixedHeight = _G.UIParent:GetHeight() - _G.MinimapCluster:GetHeight() - 100
                _G.EditModeUtil:GetRightContainerAnchor():SetPoint(right, true)
                layout(right)
            end
        end

        -- UIParentPanelManager.lua. The source loader wins over hand ports.
        defs.ToggleFrame = function(frame)
            if frame:IsShown() then _G.HideUIPanel(frame) else _G.ShowUIPanel(frame) end
        end
        do
            -- UIParent (Era), SharedXML/AddOnUtil and the named addons' Bootstrap files. Only
            -- the installed addon loader decides whether a panel is available.
            local failures = {}
            local loaders = era and env.panelDefs or defs
            loaders[era and "UIParentLoadAddOn" or "LoadAddOnWithErrorHandling"] = function(name)
                local loaded, reason = _G.C_AddOns.LoadAddOn(name)
                if not loaded and reason and not failures[name] then
                    failures[name] = true
                    if _G.SetBasicMessageDialogText and _G.ADDON_LOAD_FAILED then
                        _G.SetBasicMessageDialogText(_G.ADDON_LOAD_FAILED:format(name, _G["ADDON_" .. reason] or reason))
                    end
                end
                return loaded
            end
        end
        if not era then
            for prefix, addon in pairs({ AchievementFrame = "AchievementUI", DebugTools = "DebugTools", IslandsPartyPose = "IslandsPartyPoseUI",
                WarfrontsPartyPose = "WarfrontsPartyPoseUI", PlayerSpellsFrame = "PlayerSpells", Calendar = "Calendar", TimeManager = "TimeManager",
                ProfessionsBook = "ProfessionsBook", CollectionsJournal = "Collections", LegacySystemFrame = "LegacySystem" }) do
                defs[prefix .. "_LoadUI"] = function() return _G.LoadAddOnWithErrorHandling("Blizzard_" .. addon) end
            end
            defs.NPE_LoadUI = function()
                local name = "Blizzard_NewPlayerExperience"
                if not _G.GetTutorialsEnabled() or _G.C_AddOns.IsAddOnLoaded(name) then return end
                if _G.TutorialManager and _G.TutorialManager.CanBootstrapNPE and _G.TutorialManager.CanBootstrapNPE() then
                    return _G.LoadAddOnWithErrorHandling(name)
                end
            end
            local function legacyEnabled()
                local constants = _G.Constants and _G.Constants.LegacyConsts
                local id = constants and constants.LEGACY_REWARD_TRACK_FACTION_ID
                if not id then return false end
                return (_G.C_MajorFactions.GetCurrentRenownLevel(id) or 0) > 0
            end
            defs.ToggleLegacySystemUI = function()
                if not legacyEnabled() then return end
                if not _G.LegacySystemFrame and not _G.LegacySystemFrame_LoadUI() then return end
                if _G.LegacySystemFrame then _G.ToggleFrame(_G.LegacySystemFrame) end
            end
            -- Camelot/Blizzard_AchievementUI.lua redirects the achievements UI.
            defs.ToggleAchievementFrame = function(stats)
                if not _G.AchievementFrame_LoadUI() then return end
                if _G.AchievementFrame_ToggleAchievementFrame then _G.AchievementFrame_ToggleAchievementFrame(stats)
                elseif not _G.C_GameRules.IsGameRuleActive(_G.Enum.GameRule.AchievementsPanelDisabled) and legacyEnabled() then
                    _G.ToggleLegacyChallenges()
                end
            end
            defs.ToggleLegacyChallenges = function()
                if _G.LegacySystemFrame_LoadUI() then call(_G.LegacySystemFrame, "ToggleChallenges") end
            end
            defs.ToggleCalendar = function()
                if not _G.Calendar_LoadUI() then return end
                if _G.Calendar_Toggle then _G.Calendar_Toggle() elseif _G.CalendarFrame then _G.ToggleFrame(_G.CalendarFrame) end
            end
            defs.ToggleTimeManager = function()
                if not _G.TimeManager_LoadUI() then return end
                if _G.TimeManager_Toggle then _G.TimeManager_Toggle() elseif _G.TimeManagerFrame then _G.ToggleFrame(_G.TimeManagerFrame) end
            end
            defs.TimeManager_Toggle = function()
                local f = _G.TimeManagerFrame
                if f then f:SetShown(not f:IsShown()) end
            end
            defs.Stopwatch_Toggle = function()
                local f = _G.StopwatchFrame
                if f then f:SetShown(not f:IsShown()) end
            end
            defs.ToggleProfessionsBook = function()
                if not _G.ProfessionsBook_LoadUI() then return end
                local frame = _G.ProfessionsBookFrame or _G.ProfessionsFrame
                if frame then _G.ToggleFrame(frame)
                elseif _G.ShowProfessionsFrame then _G.ShowProfessionsFrame(); call(_G.ProfessionsFrame, "SelectBookPage") end
            end
            defs.SetCollectionsJournalShown = function(shown, tab)
                if not _G.CollectionsJournal_LoadUI() then return end
                local f = _G.CollectionsJournal
                if not f then return end
                if not shown then _G.HideUIPanel(f); return end
                _G.ShowUIPanel(f)
                if tab then
                    if _G.CollectionsJournal_SetTab then _G.CollectionsJournal_SetTab(f, tab) else f.selectedTab = tab end
                end
            end
            defs.ToggleCollectionsJournal = function(tab)
                if not _G.CollectionsJournal and not _G.CollectionsJournal_LoadUI() then return end
                local f = _G.CollectionsJournal
                if f then _G.SetCollectionsJournalShown(not (f:IsShown() and (not tab or tab == _G.PanelTemplates_GetSelectedTab(f))), tab) end
            end
            -- Blizzard_Game/Shared/Game.lua, FriendsFrame/Camelot and HelpFrame.
            defs.ToggleGroupFinderFrame = function(panel, selection)
                local style = _G.C_LFGList.GetPremadeGroupFinderStyle()
                local styles = _G.Enum.PremadeGroupFinderStyle
                if style == styles.Disabled then return end
                if style == styles.Vanilla then
                    if _G.C_AddOns.IsAddOnLoaded("Blizzard_GroupFinder_VanillaStyle") and _G.LFGVanilla_ToggleFrame then _G.LFGVanilla_ToggleFrame() end
                elseif _G.PVEFrame_ToggleFrame then _G.PVEFrame_ToggleFrame(panel, selection) end
            end
            defs.ToggleQuickJoinPanel = function()
                if _G.IsSocialUIReplacingFriendsFrame and _G.IsSocialUIReplacingFriendsFrame() then _G.SocialUIControl.ToggleToTab(_G.SocialUITabType.QuickJoin)
                else _G.ToggleFriendsFrame(_G.FRIEND_TAB_QUICK_JOIN or 3) end
            end
            defs.ToggleGuildFrame = function()
                if _G.DISALLOW_FRAME_TOGGLING or _G.UnitFactionGroup("player") == "Neutral" then return end
                if _G.IsCommunitiesUIDisabledByTrialAccount() then
                    call(_G.UIErrorsFrame, "AddMessage", _G.ERR_RESTRICTED_ACCOUNT_TRIAL, 1, 0.1, 0.1, 1)
                elseif not _G.C_Club.IsEnabled() then _G.ToggleGuildFinder()
                elseif not _G.BNConnected() then
                    call(_G.UIErrorsFrame, "AddMessage", _G.ERR_GUILD_AND_COMMUNITIES_UNAVAILABLE, 1, 0.1, 0.1, 1)
                elseif _G.C_Club.IsRestricted() == _G.Enum.ClubRestrictionReason.None then _G.ToggleCommunitiesFrame() end
            end
            -- Blizzard_CompactRaidFrameManager.lua, non-gamepad controls.
            local function collapse(hidden)
                local f = _G.CompactRaidFrameManager
                if not f then return end
                f.collapsed = hidden
                f:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", hidden and -200 or 0, -140)
                call(f.displayFrame, "SetShown", not hidden)
                call(f.toggleButtonBack, "SetShown", not hidden)
                call(f.toggleButtonForward, "SetShown", hidden)
                call(f.BottomButtons, "SetShown", not hidden)
            end
            defs.CompactRaidFrameManager_Expand = function() collapse(false) end
            defs.CompactRaidFrameManager_Collapse = function() collapse(true) end
            defs.CompactRaidFrameManager_Toggle = function()
                if _G.CompactRaidFrameManager and _G.CompactRaidFrameManager.collapsed then _G.CompactRaidFrameManager_Expand()
                else _G.CompactRaidFrameManager_Collapse() end
            end
            defs.ToggleHelpFrame = function(context)
                if (_G.Kiosk and _G.Kiosk.IsEnabled and _G.Kiosk.IsEnabled()) or not _G.HelpFrame then return end
                if _G.HelpFrame:IsShown() then _G.HideUIPanel(_G.HelpFrame) else call(_G.HelpFrame, "ShowFrame", nil, context) end
            end
        end

        -- SharedXML_Vanilla.toc loads middleclass before the UI. All classes must share its root.
        if era and env.st and env.st.generated.class then
            local library = assert(env.loadfile(env.root .. "/tests/fake_middleclass.lua"))
            local root
            root, defs.class, defs.instanceOf, defs.subclassOf, defs.includes = library()
            rawset(_G, "Object", root)
        end
        -- Blizzard_GamepadSmartNavigation/Utility.lua. Focusability and ignore status are independent.
        do
            defs.SmartNavigation_MarkFrameIgnored = function(f, localOnly)
                f[localOnly and "smartNavigationIgnoredDontPropagate" or "smartNavigationIgnored"] = true
            end
            defs.SmartNavigation_ClearIgnoreStatus = function(f)
                f.smartNavigationIgnored, f.smartNavigationIgnoredDontPropagate = nil, nil
            end
            defs.SmartNavigation_IsFrameIgnored = function(f)
                if not f then return true end
                while f do
                    if f.smartNavigationIgnored == true or f.smartNavigationIgnoredDontPropagate == true then return true end
                    f = f:GetParent()
                    if f and f.smartNavigationIgnoredDontPropagate == true then return false end
                end
                return false
            end
            defs.SmartNavigation_MarkFrameFocusable = function(f) f.smartNavigationCanFocus = true end
            defs.SmartNavigation_IsFrameFocusable = function(f) return f and f.smartNavigationCanFocus == true end
            defs.SmartNavigation_MarkFrameIgnoredContainerFrame = function(f) f.smartNavigationIgnoredContainerFrame = true end
            defs.SmartNavigation_IsIgnoredContainerFrame = function(f) return f and f.smartNavigationIgnoredContainerFrame end
            defs.SmartNavigation_CanFocusFrame = function(f)
                return (f:IsObjectType("Button") or f:IsObjectType("EditBox") or f:GetScript("OnMouseUp") ~= nil
                    or f:GetScript("OnMouseDown") ~= nil or f.smartNavigationCanFocus == true)
                    and f:GetSize() and not f.smartNavigationIgnoredContainerFrame
            end
            defs.SmartNavigation_AddJumpNavigationOverride = function(f, dir, target)
                if f and dir then f["smartNavigationOverride-" .. dir.dirKey] = target end
            end
            defs.SmartNavigation_AddIgnoreInputNavigationOverride = function(f, dir)
                defs.SmartNavigation_AddJumpNavigationOverride(f, dir, true)
            end
            defs.SmartNavigation_GetNavigationOverrideFrame = function(f, dir)
                if not f or not dir then return end
                local target = f["smartNavigationOverride-" .. dir.dirKey]
                if type(target) == "function" then return target() end
                return target
            end
            local prefix = "smartNavigationCustomCursorAnchor-"
            defs.SmartNavigation_SetCustomCursorAnchorPointForFrame = function(f, anchor)
                local point, relative, other, x, y
                if anchor then point, relative, other, x, y = anchor:Get() end
                f[prefix .. "point"], f[prefix .. "relativeTo"], f[prefix .. "relativePoint"] = point, relative, other
                f[prefix .. "x"], f[prefix .. "y"] = x, y
            end
            defs.SmartNavigation_GetCustomCursorAnchorPointForFrame = function(f)
                local point = f[prefix .. "point"]
                if not point then return nil end
                return _G.CreateAnchor(point, f[prefix .. "relativeTo"], f[prefix .. "relativePoint"], f[prefix .. "x"], f[prefix .. "y"])
            end
        end
        -- Blizzard_GameTooltip/Classic and Mainline/GameTooltip.lua.
        defs.GameTooltip_HideShoppingTooltips = function(tip)
            for _, other in pairs(tip.shoppingTooltips or {}) do other:Hide() end
        end
        defs.GameTooltip_UnitColor = function(unit)
            local index
            if _G.UnitPlayerControlled(unit) then
                if _G.UnitCanAttack(unit, "player") then
                    if _G.UnitCanAttack("player", unit) then index = 2 end
                elseif _G.UnitCanAttack("player", unit) then index = 4
                elseif _G.UnitIsPVP(unit) then index = 6 end
            else
                index = _G.UnitReaction(unit, "player")
            end
            local c = index and _G.FACTION_BAR_COLORS and _G.FACTION_BAR_COLORS[index]
            if c then return c.r, c.g, c.b end
            return 1, 1, 1
        end
        -- Moved here from before the gate (review): pool collection extras and ScrollBox/ScrollUtil answer only at level 9.
        -- Blizzard_SharedXMLBase/Pools.lua PoolCollectionBaseMixin: CreatePool takes the arguments of GetOrCreatePool; a template with
        -- no pool enumerates nothing (nop) and releases nothing.
        Coll.CreatePool = Coll.GetOrCreatePool
        function Coll:HasPool(poolKey) return self.pools[poolKey] ~= nil end
        function Coll:ReleaseAllByTemplate(template, specialization)
            local p = self:GetPool(template, specialization)
            if p then p:ReleaseAll() end
        end
        function Coll:EnumerateActiveByTemplate(template, specialization)
            local p = self:GetPool(template, specialization)
            if p then return p:EnumerateActive() end
            return function() end
        end
        -- Level 9 (#410): ScrollBoxBaseMixin, ScrollBoxListMixin and ScrollBoxMixin, the methods that answer a value
        -- (Blizzard_SharedXML/Shared/Scroll/ScrollBox.lua and ScrollController.lua). Uniform rows include spacing and padding. ScrollUtil.* is not here.
        local function box(self) return self.view end
        local function padding(self, side, getter)
            local view = box(self)
            local p = view and view.GetPadding and view:GetPadding()
            if p then
                if type(p[getter]) == "function" then return p[getter](p) end
                return p[side] or 0
            end
            return 0
        end
        local SB = fromMixins(CBR)
        function SB:EnableSnapToInterval() self.snapToInterval = true end
        function SB:GetScrollInterpolator() return self.scrollInterpolator end
        function SB:OnLoad()
            CBR.OnLoad(self)
            self.scrollInterpolator = {GetInterpolateTo = function(t) return t.interpolateTo end}
            self.isScrollController, self.panExtentPercentage, self.allowScroll = true, 0.1, true
            self.wheelPanScalar = self.wheelPanScalar or 2.0
        end
        local function listView(v) return v and v.frameFactory and v.ValidateDataRange end
        function SB:Init(view) self:SetView(view); self:ScrollToBegin() end
        function SB:SetView(view)
            if not view then error("ScrollBoxBaseMixin:SetView requires a valid view.") end
            self.view = view
            if listView(view) then
                view:SetScrollBox(self)
                for _,event in ipairs({"DataChanged","DataProviderReassigned","AcquiredFrame","InitializedFrame","ReleasedFrame"}) do
                    view:RegisterCallback("On"..event,self["OnView"..event],self)
                end
            end
        end
        function SB:GetView() return self.view end
        function SB:HasView() return self.view ~= nil end
        function SB:GetScrollTarget() return self.ScrollTarget end
        function SB:IsHorizontal() return self.isHorizontal == true or (self.view ~= nil and self.view.isHorizontal == true) end
        function SB:GetScrollPercentage() return self.scrollPercentage or 0 end
        function SB:SetScrollPercentage(p)
            p = math.max(0, math.min(1, p))
            if listView(box(self)) and self:GetScrollPercentage() ~= p then
                return self:SetScrollPercentageInternal(p)
            end
            self.scrollPercentage = p
        end
        function SB:ScrollToBegin() self:SetScrollPercentage(0) end
        function SB:ScrollToEnd() self:SetScrollPercentage(1) end
        function SB:IsScrollAllowed() return self.allowScroll ~= false end
        function SB:SetScrollAllowed(allow) self.allowScroll = allow end
        function SB:CanInterpolateScroll() return self.canInterpolateScroll == true end
        function SB:GetPanExtent() local v = box(self); return v and v.GetPanExtent and v:GetPanExtent(self) or 0 end
        function SB:SetPanExtent(e) local v = box(self); if v and v.SetPanExtent then v:SetPanExtent(e) end end
        function SB:GetExtent() return 0 end
        function SB:GetVisibleExtent()
            local e = self:IsHorizontal() and self:GetWidth() or self:GetHeight()
            return math.floor((e or 0) + 0.5)
        end
        function SB:GetDerivedExtent()
            local view = box(self)
            if listView(view) then return view:GetExtent() end
            local dp = view and view.GetDataProvider and view:GetDataProvider()
            local size = dp and dp.GetSize and dp:GetSize() or 0
            local extent = view and view.GetElementExtent and view:GetElementExtent()
            if size == 0 or type(extent) ~= "number" then return 0 end
            local padding = view.GetPadding and view:GetPadding()
            local content = size * extent
            -- The packaged view materializes every row. Factories may mix
            -- templates of different heights (W6 reputation headers and entries).
            if env.level9 and view.frames and #view.frames == size and (view.elementFactory or view.elementExtentCalculator) then
                content = 0
                for _, row in ipairs(view.frames) do
                    content = content + (self:IsHorizontal() and row:GetWidth() or row:GetHeight())
                end
            end
            return content + (size - 1) * (padding and padding.spacing or 0) + self:GetExtentPadding()
        end
        SB.RecalculateDerivedExtent = SB.GetDerivedExtent
        function SB:GetDerivedScrollRange() return math.max(0, self:GetDerivedExtent() - self:GetVisibleExtent()) end
        function SB:GetDerivedScrollOffset() return self:GetDerivedScrollRange() * self:GetScrollPercentage() end
        function SB:GetVisibleExtentPercentage()
            local extent = self:GetDerivedExtent()
            if extent > 0 then return self:GetVisibleExtent() / extent end
            return 0
        end
        function SB:CalculatePanExtentPercentage()
            local range = self:GetDerivedScrollRange()
            if range > 0 then return self:GetPanExtent() / range end
            return 0
        end
        -- ScrollController.lua: the pan percentage a box or bar keeps (default 0.1) and the wheel's share of it.
        function SB:GetPanExtentPercentage() return self.panExtentPercentage or 0.1 end
        function SB:SetPanExtentPercentage(p) self.panExtentPercentage = math.max(0, math.min(1, p)) end
        function SB:GetWheelPanPercentage() return math.max(0, math.min(1, self:GetPanExtentPercentage() * (self.wheelPanScalar or 2.0))) end
        function SB:IsAtBegin() return math.abs(self:GetScrollPercentage()) < 1e-6 end
        function SB:IsAtEnd() return math.abs(self:GetScrollPercentage() - 1) < 1e-6 end
        function SB:CalculateScrollPercentage()
            local range = self:GetDerivedScrollRange()
            if range > 0 then return self:GetDerivedScrollOffset() / range end
            return 0
        end
        function SB:HasScrollableExtent()
            local p = self:GetVisibleExtentPercentage()
            return p > 1e-6 and p < 1 - 1e-6 -- MathUtil.Epsilon
        end
        function SB:ScrollToOffset(offset)
            local range = self:GetDerivedScrollRange()
            if range > 0 then self:SetScrollPercentage(offset / range) end
        end
        function SB:SetAlignmentOverlapIgnored(i) self.alignmentOverlapIgnored = i end
        function SB:IsAlignmentOverlapIgnored() return self.alignmentOverlapIgnored end
        function SB:SetEdgeFadeLength(length)
            length = math.abs(length)
            self.edgeFade = self:IsHorizontal() and _G.CreateVector2D(length, 0) or _G.CreateVector2D(0, length)
        end
        function SB:HasEdgeFade() return self.edgeFade ~= nil end
        function SB:ClearEdgeFade() self.edgeFade = nil end
        function SB:CalculateEdgeFade()
            local first, second = 1, 1
            local offset = self:GetScrollPercentage()
            if offset < 0.15 then first = offset / 0.15 end
            if offset > 0.85 then second = 1 - (offset - 0.85) / 0.15 end
            return math.max(0, math.min(1, first)), math.max(0, math.min(1, second))
        end
        function SB:ShouldUseShadowsForEdgeFade() return self.alwaysUseShadowsForEdgeFade or not self:HasEdgeFade() end
        function SB:SetUseShadowsForEdgeFade(use) self.alwaysUseShadowsForEdgeFade = use end
        function SB:SetPadding(p) local v = box(self); if v and v.SetPadding then v:SetPadding(p) end end
        function SB:GetPadding() local v = box(self); return v and v.GetPadding and v:GetPadding() or nil end
        function SB:GetLeftPadding() return padding(self, "left", "GetLeft") end
        function SB:GetTopPadding() return padding(self, "top", "GetTop") end
        function SB:GetRightPadding() return padding(self, "right", "GetRight") end
        function SB:GetBottomPadding() return padding(self, "bottom", "GetBottom") end
        function SB:GetUpperPadding() return self:IsHorizontal() and self:GetLeftPadding() or self:GetTopPadding() end
        function SB:GetLowerPadding() return self:IsHorizontal() and self:GetRightPadding() or self:GetBottomPadding() end
        function SB:GetExtentPadding() return self:GetUpperPadding() + self:GetLowerPadding() end
        -- Row frames from the view (#377): populated when a ScrollBoxList binds a data provider.
        function SB:GetFrames() local v = box(self); return v and v.frames or {} end
        function SB:GetFrameCount() local v = box(self); return v and v.frames and #v.frames or 0 end
        function SB:FindFrame(elem) local v = box(self); return v and v.frameByData and elem ~= nil and v.frameByData[elem] or nil end
        function SB:FindFrameByPredicate(pred)
            local v = box(self)
            if not v or type(pred) ~= "function" then return nil end
            for _, f in ipairs(v.frames or {}) do
                if pred(f, v.dataByFrame and v.dataByFrame[f]) then return f end
            end
            return nil
        end
        defs.ScrollBoxBaseMixin = SB

        local SL = fromMixins(SB)
        local function provider(self)
            local v = box(self)
            return v and v.GetDataProvider and v:GetDataProvider() or nil
        end
        function SL:Init(view) self:Flush(); SB.Init(self, view) end
        function SL:Flush()
            local v = box(self)
            if listView(v) then
                v:UnregisterCallback("OnDataChanged",self)
                v:Flush()
                v:UnregisterCallback("OnDataProviderReassigned",self)
                for _,event in ipairs({"OnAcquiredFrame","OnInitializedFrame","OnReleasedFrame"}) do
                    v:UnregisterCallback(event,self)
                end
                return
            end
            if v and v.FlushFrames then v:FlushFrames() end
        end
        function SL:ForEachFrame(fn)
            local v = box(self)
            if v and v.ForEachFrame then v:ForEachFrame(fn) end
        end
        function SL:ReverseForEachFrame(fn)
            local v = box(self)
            if v and v.ReverseForEachFrame then v:ReverseForEachFrame(fn) end
        end
        function SL:EnumerateFrames()
            local v = box(self)
            return ipairs(v and v.frames or {})
        end
        function SL:ReinitializeFrames()
            local v = box(self)
            if listView(v) then
                v:RecalculateExtent(self)
                return self:Update(true)
            end
            if v and v.LayoutFrames then v:LayoutFrames(self) end
        end
        function SL:FullUpdate(immediate)
            local function update(list)
                list:SetScript("OnUpdate", nil)
                list:FullUpdateInternal()
            end
            if immediate then update(self) else self:SetScript("OnUpdate", update) end
        end
        function SL:FullUpdateInternal()
            -- As ScrollBoxBaseMixin:FullUpdateInternal: measuring here reports the size, and the handler must not
            -- update a view whose extents are not calculated yet.
            local resized = self:GetScript("OnSizeChanged")
            self:SetScript("OnSizeChanged", nil)
            local offset = self:GetDerivedScrollOffset()
            self:ReinitializeFrames()
            local range = self:GetDerivedScrollRange()
            self:SetScrollPercentage(range > 0 and offset/range or 0)
            self:SetPanExtentPercentage(self:CalculatePanExtentPercentage())
            self:TriggerEvent("OnLayout")
            self:SetScript("OnSizeChanged", resized)
        end
        function SL:GetDataProvider() return provider(self) end
        function SL:HasDataProvider() return provider(self) ~= nil end
        function SL:RemoveDataProvider()
            local v = box(self)
            if listView(v) then return v:RemoveDataProvider() end
            if v then v.dataProvider = nil; if v.FlushFrames then v:FlushFrames() end end
        end
        function SL:FlushDataProvider()
            local p = provider(self)
            if p then p:Flush() end
            local v = box(self)
            if v and v.FlushFrames then v:FlushFrames() end
        end
        function SL:SetDataProvider(dp, retainScrollPosition)
            local v = box(self)
            if not v then error("A view is required before assigning the data provider.") end
            if listView(v) then
                if not retainScrollPosition then self:ScrollToBegin() end
                return v:SetDataProvider(dp)
            end
            local prev = v.dataProvider
            if prev and prev ~= dp and type(prev.UnregisterCallback) == "function" then
                prev:UnregisterCallback("OnSizeChanged", self)
                prev:UnregisterCallback("OnSort", self)
            end
            v:SetDataProvider(dp)
            -- Packaged views store the provider directly, without the source
            -- OnViewDataProviderReassigned subscription installed by Init.
            self:TriggerEvent("OnDataProviderReassigned")
            if type(dp) == "table" and type(dp.RegisterCallback) == "function" then
                dp:RegisterCallback("OnSizeChanged", function() if v.LayoutFrames then v:LayoutFrames(self) end end, self)
                dp:RegisterCallback("OnSort", function() if v.LayoutFrames then v:LayoutFrames(self) end end, self)
            end
            if v.LayoutFrames then v:LayoutFrames(self) end
            if not retainScrollPosition then self:ScrollToBegin() end
        end
        function SL:GetDataProviderSize() local p = provider(self); return p and p:GetSize() or 0 end
        function SL:ForEachElementData(fn) local p = provider(self); if p then p:ForEach(fn) end end
        function SL:ReverseForEachElementData(fn) local p = provider(self); if p then p:ReverseForEach(fn) end end
        function SL:EnumerateDataProviderEntireRange() local p = provider(self); if p then return p:Enumerate() end; return function() end end
        function SL:EnumerateDataProvider(a, b) local p = provider(self); if p then return p:Enumerate(a, b) end; return function() end end
        function SL:FindElementData(i) local p = provider(self); return p and p:Find(i) end
        function SL:FindElementDataByPredicate(pred) local p = provider(self); return p and p:FindElementDataByPredicate(pred) end
        function SL:FindElementDataIndex(d) local p = provider(self); if p then return (p:FindIndex(d)) end end
        function SL:FindElementDataIndexByPredicate(pred) local p = provider(self); return p and p:FindIndexByPredicate(pred) end
        function SL:FindByPredicate(pred) local p = provider(self); if p then return p:FindByPredicate(pred) end end
        function SL:FindFrameElementDataIndex(frame)
            local v = box(self)
            return v and v.indexByFrame and frame ~= nil and v.indexByFrame[frame] or nil
        end
        function SL:ContainsElementDataByPredicate(pred) local p = provider(self); return p ~= nil and p:ContainsByPredicate(pred) end
        function SL:GetDataIndexBegin() local n = self:GetFrameCount(); return n > 0 and 1 or 0 end
        function SL:GetDataIndexEnd() return self:GetFrameCount() end
        -- Tree views translate visible indices. Flat legacy views use the provider directly.
        for _,key in ipairs({"GetDataProviderSize","ForEachElementData","ReverseForEachElementData",
                "EnumerateDataProviderEntireRange","EnumerateDataProvider","FindElementData",
                "FindElementDataByPredicate","FindElementDataIndex","FindElementDataIndexByPredicate",
                "FindByPredicate","ContainsElementDataByPredicate","FindFrame","FindFrameByPredicate",
                "FindFrameElementDataIndex","GetDataIndexBegin","GetDataIndexEnd"}) do
            local fallback = SL[key]
            SL[key] = function(self,...)
                local v = box(self)
                if listView(v) and v[key] then return v[key](v,...) end
                return fallback(self,...)
            end
        end
        function SL:IsVirtualized()
            local v = self and self.GetView and self:GetView()
            if v and v.IsVirtualized then return v:IsVirtualized() end
            return true
        end
        defs.ScrollBoxListMixin = SL

        defs.ScrollBoxMixin = fromMixins(SB)

        -- ScrollBarMixin (Blizzard_SharedXML/Shared/Scroll/ScrollBar.lua): the getters and setters that keep a value. Nothing is drawn
        -- or interpolated; a bar starts at 0 with a visible extent of 0 (no scrollable extent), as the source's getters answer.
        local SBar = fromMixins(CBR, {EnableSnapToInterval = SB.EnableSnapToInterval})
        for _, name in ipairs({ "GetScrollPercentage", "SetScrollPercentage", "GetPanExtentPercentage", "SetPanExtentPercentage",
            "GetWheelPanPercentage", "IsAtBegin", "IsAtEnd", "IsScrollAllowed", "SetScrollAllowed", "IsHorizontal" }) do SBar[name] = SB[name] end
        function SBar:OnLoad() SB.OnLoad(self) end
        function SBar:SetScrollPercentage(p)
            SB.SetScrollPercentage(self, p)
            if self.callbacks then self:TriggerEvent("OnScroll", self:GetScrollPercentage()) end
        end
        function SBar:SetScrollAllowed(allowed)
            if self:IsScrollAllowed() == allowed then return end
            SB.SetScrollAllowed(self, allowed)
            if self.callbacks then self:TriggerEvent("OnAllowScrollChanged", allowed) end
        end
        function SBar:Init(visible, pan)
            self:SetScrollPercentage(0); self:SetPanExtentPercentage(pan or 0.1); self:SetVisibleExtentPercentage(visible or 0)
        end
        function SBar:SetVisibleExtentPercentage(p) self.visibleExtentPercentage = math.max(0, math.min(1, p)) end
        function SBar:GetVisibleExtentPercentage() return self.visibleExtentPercentage or 0 end
        function SBar:ScrollToBegin() self:SetScrollPercentage(0) end
        function SBar:ScrollToEnd() self:SetScrollPercentage(1) end
        function SBar:HasScrollableExtent()
            local p = self:GetVisibleExtentPercentage()
            return p > 1e-6 and p < 1 - 1e-6
        end
        function SBar:CanInterpolateScroll() return false end
        -- ScrollBar.lua: GetTrack answers self.Track and GetThumb its Thumb (the XML's parentKey children).
        function SBar:GetTrack() return self.Track end
        function SBar:GetThumb() local t = self:GetTrack(); return t and t.Thumb end
        defs.ScrollBarMixin = SBar

        -- Blizzard_DeprecatedActionBar/Deprecated_ActionBar.lua (forever and era): the global bar-index getters call C_ActionBar (#410).
        for _, name in ipairs({ "GetBonusBarIndex", "GetExtraBarIndex", "GetMultiCastBarIndex", "GetOverrideBarIndex", "GetTempShapeshiftBarIndex",
            "GetVehicleBarIndex" }) do
            defs[name] = function(...)
                local c = rawget(_G, "C_ActionBar")
                local fn = type(c) == "table" and c[name]
                if type(fn) == "function" then return fn(...) end
            end
        end
        -- Blizzard_SharedXML/Shared/Scroll/ScrollUtil.lua: the helpers an addon calls on a ScrollBox. Nothing is laid out or dragged.
        -- A behavior object (drag, selection) keeps what its Set* methods are given and answers it from Get*/Is*; any other method of
        -- it does nothing and answers nothing (unmeasured, chosen, gap W6: the source's behaviors are large and need a drawn ScrollBox).
        local function behavior()
            local b, kept = {}, {}
            return setmetatable(b, { __index = function(_, k)
                if type(k) ~= "string" then return nil end
                local what = k:match("^Set(%w+)$")
                if what then return function(self, ...) kept[what] = (...); return self end end
                if k:match("^Get") or k:match("^Is") then
                    local key = k:match("^Get(%w+)$") or k:match("^Is(%w+)$")
                    return function() return kept[key] end
                end
                return function() end
            end })
        end
        local function registerBar(box, bar)
            if bar.registeredScrollBox and bar.registeredScrollBox ~= box then
                error("ScrollUtil.RegisterScrollBoxWithScrollBar expected a 1:1 pairing, but this ScrollBar is already registered with another ScrollBox.")
            end
            if not bar.registeredScrollBox then
                bar:RegisterCallback("OnScroll", function(_, p) box:SetScrollPercentage(p, true) end, box)
                bar:RegisterCallback("OnAllowScrollChanged", function(_, allow) box:SetScrollAllowed(allow) end, box)
                bar.registeredScrollBox = box
            end
        end
        local function bindScroll(box, bar)
            if box.registeredScrollBar and box.registeredScrollBar ~= bar then
                error("ScrollUtil.RegisterScrollBoxWithScrollBar expected a 1:1 pairing, but this ScrollBox is already registered with another ScrollBar.")
            end
            if not box.registeredScrollBar then
                box:RegisterCallback("OnScroll", function(_, pos, visible, pan)
                    bar:SetScrollPercentage(pos, true)
                    bar:SetVisibleExtentPercentage(visible)
                    bar:SetPanExtentPercentage(pan)
                end, bar)
                box:RegisterCallback("OnSizeChanged", function(_, _, _, visible) bar:SetVisibleExtentPercentage(visible) end, bar)
                box:RegisterCallback("OnAllowScrollChanged", function(_, allow) bar:SetScrollAllowed(allow) end, bar)
                box.registeredScrollBar = bar
            end
            registerBar(box, bar)
            if not bar:CanInterpolateScroll() or not box:CanInterpolateScroll() then
                bar:SetInterpolateScroll(false)
                box:SetInterpolateScroll(false)
            end
        end
        local function onScrollBox(box, bar, view)
            -- Legacy fixtures with plain tables only record their binding.
            if not (box.RegisterCallback and bar.RegisterCallback and box.CanInterpolateScroll and bar.CanInterpolateScroll) then
                if listView(view) and box.Init and box.GetScrollTarget then box:Init(view) end
                box.view, box.scrollBar = view, bar
                return
            end
            bindScroll(box, bar)
            box:Init(view)
            bar:Init(box:GetVisibleExtentPercentage(), box:CalculatePanExtentPercentage())
        end
        defs["ScrollUtil.InitScrollBoxWithScrollBar"] = onScrollBox
        defs["ScrollUtil.InitScrollBoxListWithScrollBar"] = onScrollBox
        defs["ScrollUtil.RegisterScrollBoxWithScrollBar"] = function(box, bar)
            if box.RegisterCallback and bar.RegisterCallback and box.CanInterpolateScroll and bar.CanInterpolateScroll then
                bindScroll(box, bar)
            else
                box.scrollBar = bar
            end
        end
        defs["ScrollUtil.InitScrollBar"] = function(box, bar)
            registerBar(box, bar)
            bar:Init(box:GetVisibleExtentPercentage(), box:CalculatePanExtentPercentage())
        end
        defs["ScrollUtil.InitScrollFrameWithScrollBar"] = function(scrollFrame, scrollBar) scrollFrame.scrollBar = scrollBar end
        defs["ScrollUtil.InitScrollingMessageFrameWithScrollBar"] = function(messageFrame, scrollBar) messageFrame.scrollBar = scrollBar end
        defs["ScrollUtil.AddManagedScrollBarVisibilityBehavior"] = function(box, bar, withBar, withoutBar)
            local mixin = _G.ManagedScrollBarVisibilityBehaviorMixin
            -- The simple list view does not report its layout, so its bar would never follow the rows.
            if not (mixin and box.view and listView(box.view)) then return behavior() end
            return _G.CreateAndInitFromMixin(mixin, box, bar, withBar, withoutBar)
        end
        defs["ScrollUtil.AddResizableChildrenBehavior"] = function(box)
            local function resize() box:FullUpdate(false) end
            local function subscribe(frame)
                if CBR.DoesFrameHaveEvent(frame, "OnSizeChanged") then frame:RegisterCallback("OnSizeChanged", resize, box) end
            end
            local function acquire(_, frame) subscribe(frame) end
            local function release(_, frame)
                if CBR.DoesFrameHaveEvent(frame, "OnSizeChanged") then frame:UnregisterCallback("OnSizeChanged", box) end
            end
            box:RegisterCallback("OnAcquiredFrame", acquire, acquire)
            box:RegisterCallback("OnReleasedFrame", release, release)
            box:ForEachFrame(subscribe)
        end
        defs["ScrollUtil.AddSelectionBehavior"] = function() return behavior() end
        defs["ScrollUtil.AddLinearDragBehavior"] = function() return behavior() end
        defs["ScrollUtil.AddTreeDragBehavior"] = function() return behavior() end
        -- InitDefaultLinearDragBehavior and InitDefaultTreeDragBehavior add the behavior and set its area margin and callbacks (source
        -- lines 1583-1594); the tree one sets the margin 5 itself.
        defs["ScrollUtil.InitDefaultLinearDragBehavior"] = function() return behavior() end
        defs["ScrollUtil.InitDefaultTreeDragBehavior"] = function() local b = behavior(); b:SetAreaIntersectMargin(5); return b end
        -- A frame callback is registered with the ScrollBox's own RegisterCallback when it has one (a ScrollBox made from the census has
        -- none, and no frame is ever made, so the callback never runs).
        local function frameCallback(event)
            return function(scrollBox, callback, owner)
                local reg = type(scrollBox) == "table" and scrollBox.RegisterCallback
                if type(reg) == "function" then pcall(reg, scrollBox, event, callback, owner) end
            end
        end
        defs["ScrollUtil.AddInitializedFrameCallback"] = frameCallback("OnInitializedFrame")
        defs["ScrollUtil.AddAcquiredFrameCallback"] = frameCallback("OnAcquiredFrame")
        defs["ScrollUtil.AddReleasedFrameCallback"] = frameCallback("OnReleasedFrame")
        defs["ScrollUtil.EnableSnapToInterval"] = function(box, bar)
            box:EnableSnapToInterval()
            bar:EnableSnapToInterval()
        end
        defs["ScrollUtil.CalculateScrollBoxElementExtent"] = function(count, extent, spacing)
            return count * extent + math.max(0, count - 1) * spacing
        end
        defs["ScrollUtil.GetScrollableDirections"] = function(box)
            local p = box:GetScrollInterpolator():GetInterpolateTo() or box:GetScrollPercentage()
            local enabled = box:HasScrollableExtent() and box:IsScrollAllowed()
            return enabled and p > 1e-6, enabled and p < 1 - 1e-6
        end
        defs["ScrollUtil.AlternateDataValue"] = function(provider, predicate, field)
            -- Both clients reset to true even for an explicit false initial value.
            local odd = true
            for _, node in provider:EnumerateEntireRange() do
                local data = node:GetData()
                if predicate and predicate(data) then odd = true
                else data[field or "odd"] = odd; odd = not odd end
            end
        end
        defs["ScrollUtil.RegisterAlternateRowBehavior"] = function(box, callback)
            local function changed()
                local i = box:GetDataIndexBegin()
                box:ForEachFrame(function(frame) callback(frame, i % 2 == 0); i = i + 1 end)
            end
            box:RegisterCallback("OnDataRangeChanged", changed, changed)
        end
        defs["ScrollUtil.RegisterTableBuilder"] = function(box, builder, translate)
            local function add(_, frame, data) builder:AddRow(frame, translate(data)) end
            local function remove(_, frame, data) builder:RemoveRow(frame, translate(data)) end
            box:RegisterCallback("OnInitializedFrame", add, add)
            box:RegisterCallback("OnReleasedFrame", remove, remove)
        end
        defs["ScrollUtil.GenerateCursorFactory"] = function(box)
            return function(data)
                local view = box:GetView()
                local template = view:GetFactoryDataFromElementData(data)
                return template, function(cursor, candidate, element)
                    cursor:SetSize(candidate:GetSize())
                    local _, init = view:GetFactoryDataFromElementData(element)
                    if init then init(cursor, element) end
                end
            end
        end
        local function createInit(mixin, ...)
            local o = fromMixins(mixin)
            if o.Init then o:Init(...) end
            return o
        end
        local function copyTable(t)
            if type(t) ~= "table" then return t end
            local o = {}
            for k, v in pairs(t) do o[k] = copyTable(v) end
            return o
        end

        ------------------------------------------------------------ WorldMapFrame data providers (#386)
        -- Blizzard_MapCanvas/MapCanvas_DataProviderBase.lua (MapCanvasDataProviderMixin, MapCanvasPinMixin) and
        -- Blizzard_MapCanvas/Blizzard_MapCanvas.lua (MapCanvasMixin: OnLoad, SetMapID, AddDataProvider, AcquirePin ...), era and forever.
        -- Pins use supplied canvas dimensions, zoom levels and inset transforms. No terrain drawing or collision nudging.
        local DPM = {}
        function DPM:OnAdded(owningMap) self.owningMap = owningMap end
        function DPM:OnRemoved(owningMap)
            assert(owningMap == self.owningMap)
            self.owningMap = nil
            if self.registeredEvents then
                for event in pairs(self.registeredEvents) do owningMap:UnregisterEvent(event) end
                self.registeredEvents = nil
            end
        end
        function DPM:GetMap() return self.owningMap end
        function DPM:OnMapChanged() self:RefreshAllData() end
        function DPM:RegisterEvent(event)
            self.registeredEvents = self.registeredEvents or {}
            if not self.registeredEvents[event] then
                self.registeredEvents[event] = true
                self:GetMap():AddDataProviderEvent(event)
            end
        end
        function DPM:UnregisterEvent(event)
            if self.registeredEvents and self.registeredEvents[event] then
                self.registeredEvents[event] = nil
                self:GetMap():RemoveDataProviderEvent(event)
            end
        end
        function DPM:SignalEvent(event, ...)
            if self.registeredEvents and self.registeredEvents[event] then
                local handler = self.OnEvent
                handler(self, event, ...)
                if env.st and env.st.providerDelivered then env.st.providerDelivered(event, handler) end
            end
        end
        defs.MapCanvasDataProviderMixin = DPM
        local PIN = {}
        function PIN:GetMap() return self.owningMap end
        function PIN:SetPosition(x, y, insetIndex)
            self.normalizedX, self.normalizedY, self.insetIndex = x, y, insetIndex
            self:GetMap():SetPinPosition(self, x, y, insetIndex)
        end
        function PIN:GetPosition() return self.normalizedX, self.normalizedY, self.insetIndex end
        function PIN:GetGlobalPosition()
            if self.insetIndex then return self:GetMap():GetGlobalPosition(self:GetPosition()) end
            return self.normalizedX, self.normalizedY
        end
        function PIN:ApplyCurrentPosition() self:GetMap():ApplyPinPosition(self, self:GetPosition()) end
        function PIN:SetDataProvider(provider) self.dataProvider = provider end
        function PIN:GetDataProvider() return self.dataProvider end
        if not era then
            function PIN:SetOwningMap(map) self.owningMap, self.lastOwningMapID = map, map and map:GetMapID() or 0 end
            function PIN:GetOwningMap() return self.owningMap end
            function PIN:GetLastDisplayMap() return self.lastOwningMapID end
        end
        function PIN:SetIgnoreGlobalPinScale(ignore) self.ignoreGlobalPinScale = ignore end
        function PIN:IsIgnoringGlobalPinScale() return not not self.ignoreGlobalPinScale end
        function PIN:SetScalingLimits(factor, first, last)
            self.scaleFactor = factor
            self.startScale = first and math.max(first, .01) or nil
            self.endScale = last and math.max(last, .01) or nil
        end
        function PIN:SetScaleStyle(style)
            if style == 1 then self:SetScalingLimits(1.5, 0, 2.55)
            elseif style == 2 then self:SetScalingLimits(1.5, .825, 0)
            elseif style == 3 then
                self:SetScalingLimits()
                self:SetScale(self:IsIgnoringGlobalPinScale() and 1 or self:GetMap():GetGlobalPinScale())
            end
        end
        function PIN:SetAlphaLimits(factor, first, last)
            self.alphaFactor, self.startAlpha, self.endAlpha = factor, first, last
        end
        function PIN:SetAlphaStyle(style)
            if style == 1 then self:SetAlphaLimits(2, 0, 1)
            elseif style == 2 then self:SetAlphaLimits(2, 1, 0)
            elseif style == 3 then self:SetAlphaLimits() end
        end
        function PIN:ApplyCurrentScale()
            local map, scale = self:GetMap()
            if self.startScale and self.endScale then
                scale = _G.Lerp(self.startScale, self.endScale, _G.Saturate(self.scaleFactor * map:GetCanvasZoomPercent())) / map:GetCanvasScale()
            elseif not self:IsIgnoringGlobalPinScale() then scale = 1 end
            if scale then
                if not self:IsIgnoringGlobalPinScale() then scale = scale * map:GetGlobalPinScale() end
                self:SetScale(scale)
                self:ApplyCurrentPosition()
            end
        end
        function PIN:ApplyCurrentAlpha()
            if self.alphaFactor and self.startAlpha and self.endAlpha then
                local alpha = _G.Lerp(self.startAlpha, self.endAlpha, _G.Saturate(self.alphaFactor * self:GetMap():GetCanvasZoomPercent()))
                self:SetAlpha(alpha)
                self:SetShown(alpha > .05)
            end
        end
        function PIN:OnCanvasScaleChanged()
            self:ApplyCurrentScale()
            self:ApplyCurrentAlpha()
        end
        defs.MapCanvasPinMixin = PIN

        -- The members of the census frame (WorldMapFrame): the harness sets them after the modules load (H.level8).
        local function newMap()
            local M = {}
            -- OnLoad keeps these tables (the harness sets pinPools too): a fresh map has none of the above filled.
            function M:AddDataProvider(dataProvider)
                self.dataProviders[dataProvider] = true
                dataProvider:OnAdded(self)
            end
            function M:RemoveDataProvider(dataProvider)
                dataProvider:RemoveAllData()
                self.dataProviders[dataProvider] = nil
                dataProvider:OnRemoved(self)
            end
            function M:AddDataProviderEvent(event)
                self.dataProviderEventsCount[event] = (self.dataProviderEventsCount[event] or 0) + 1
                call(self, "RegisterEvent", event)
            end
            function M:RemoveDataProviderEvent(event)
                local n = self.dataProviderEventsCount[event]
                if n then
                    self.dataProviderEventsCount[event] = n - 1
                    if n - 1 == 0 then self.dataProviderEventsCount[event] = nil; call(self, "UnregisterEvent", event) end
                end
            end
            function M:RefreshAllDataProviders(fromOnShow)
                -- Forever's MapCanvasRefreshAllDataProvidersCallback reads a global, outside the method's scope.
                if not era then fromOnShow = rawget(_G, "fromOnShow") end
                for provider in pairs(self.dataProviders) do provider:RefreshAllData(fromOnShow) end
            end
            function M:OnShow()
                self:RefreshAllDataProviders(true)
                for provider in pairs(self.dataProviders) do provider:OnShow() end
                if not era then self:RegisterEvent("HANDLE_UI_ACTION") end
            end
            function M:OnHide()
                if not era then self:UnregisterEvent("HANDLE_UI_ACTION") end
                for provider in pairs(self.dataProviders) do provider:OnHide() end
            end
            function M:OnEvent(event, ...)
                if not era and event == "HANDLE_UI_ACTION" then
                    if (...) == Enum.UIActionType.UpdateMapSystem then self:RefreshAllDataProviders() end
                    return
                end
                for provider in pairs(self.dataProviders) do provider:SignalEvent(event, ...) end
            end
            function M:SetMapID(mapID)
                if self.mapID ~= mapID then
                    self.mapID = mapID
                    for dataProvider in pairs(self.dataProviders) do dataProvider:OnMapChanged() end
                end
            end
            function M:GetMapID()
                if self.mapID then return self.mapID end
                local mu = _G.MapUtil
                if type(mu) == "table" and type(mu.GetDisplayableMapForPlayer) == "function" then return mu.GetDisplayableMapForPlayer() end
            end
            function M:SetPinTemplateType(template, kind) self.pinTemplateTypes[template] = kind end
            function M:GetPinTemplateType(template)
                local kind = self.pinTemplateTypes[template]
                if not kind then
                    local info = _G.C_XMLUtil and _G.C_XMLUtil.GetTemplateInfo and _G.C_XMLUtil.GetTemplateInfo(template)
                    kind = type(info) == "table" and info.type or "FRAME"
                    self.pinTemplateTypes[template] = kind
                end
                return kind
            end
            local function onPinReleased(pool, pin)
                defs.Pool_HideAndClearAnchors(pool, pin)
                call(pin, "OnReleased")
                pin.pinTemplate = nil
                if pin.SetOwningMap then pin:SetOwningMap(nil) else pin.owningMap = nil end
            end
            function M:AcquirePin(template, ...)
                if not self.pinPools[template] then
                    self.pinPools[template] = defs.CreateFramePool(self:GetPinTemplateType(template), self:GetCanvas(), template, onPinReleased)
                end
                local pin, new = self.pinPools[template]:Acquire()
                pin.pinTemplate = template
                if pin.SetOwningMap then pin:SetOwningMap(self) else pin.owningMap = self end
                if new then call(pin, "OnLoad") end
                call(pin, "Show")
                call(pin, "OnAcquired", ...)
                return pin
            end
            function M:RemovePin(pin) self.pinPools[pin.pinTemplate]:Release(pin) end
            function M:RemoveAllPinsByTemplate(template)
                if self.pinPools[template] then self.pinPools[template]:ReleaseAll() end
            end
            function M:EnumeratePinsByTemplate(template)
                if self.pinPools[template] then return self.pinPools[template]:EnumerateActive() end
                return noop
            end
            function M:GetNumActivePinsByTemplate(template)
                return self.pinPools[template] and self.pinPools[template]:GetNumActive() or 0
            end
            -- Blizzard_MapCanvas MapCanvasMixin:GetCanvasScale answers the scroll container's canvas scale, a number; measured (gap W22,
            -- CTProbe v19: 0.57884237628259 on Era 1.15.9.71313, 0.6956087215218 on Forever 1.60.1.71309). Leatrix_Maps divides by it.
            local defaultCanvasScale = era and 0.57884237628259 or 0.6956087215218
            function M:GetCanvas() return self.ScrollContainer.Child end
            function M:GetCanvasContainer() return self.ScrollContainer end
            function M:GetCanvasScale()
                local sc = self.ScrollContainer
                if sc.currentScale and sc.currentScale ~= 0 then return sc.currentScale end
                if sc.targetScale and sc.targetScale ~= 0 then return sc.targetScale end
                return self._canvasScale or defaultCanvasScale
            end
            function M:GetCanvasZoomPercent()
                local levels = self.ScrollContainer.zoomLevels
                if not levels or #levels < 2 then return 0 end
                local first, last = levels[1].scale, levels[#levels].scale
                return first == last and 0 or (self:GetCanvasScale() - first) / (last - first)
            end
            function M:GetGlobalPinScale() return self.globalPinScale or 1 end
            if not era then
                function M:ExecuteOnAllPins(callback, ...)
                    for pin in self:EnumerateAllPins() do callback(pin, ...) end
                end
            end
            function M:SetGlobalPinScale(scale)
                if self.globalPinScale ~= scale then
                    self.globalPinScale = scale
                    for pin in self:EnumerateAllPins() do pin:ApplyCurrentScale() end
                end
            end
            function M:SetPinPosition(pin, x, y, inset) self:ApplyPinPosition(pin, x, y, inset) end
            function M:ApplyPinPosition(pin, x, y, inset)
                if inset then
                    local region = self.mapInsetsByIndex and self.mapInsetsByIndex[inset]
                    if region then
                        region:SetLocalPinPosition(pin, x, y)
                        call(pin, "ApplyFrameLevel")
                    end
                    return
                end
                pin:ClearAllPoints()
                if x and y then
                    local dx, dy = call(pin, "GetNudgeVector")
                    if dx and dy then
                        local amount = pin:GetNudgeFactor() * pin:GetNudgeTargetFactor() * pin:GetNudgeZoomFactor()
                        x, y = x + dx*amount, y + dy*amount
                    end
                    local canvas, scale = self:GetCanvas(), pin:GetScale()
                    pin:SetParent(canvas)
                    call(pin, "ApplyFrameLevel")
                    pin:SetPoint("CENTER", canvas, "TOPLEFT", canvas:GetWidth() * x / scale, -canvas:GetHeight() * y / scale)
                end
            end
            function M:GetGlobalPosition(x, y, inset)
                local region = self.mapInsetsByIndex and self.mapInsetsByIndex[inset]
                if region then return region:GetGlobalPosition(x, y) end
                return x, y
            end
            function M:EnumerateAllPins()
                local list = {}
                for _, pool in pairs(self.pinPools) do for pin in pool:EnumerateActive() do list[#list + 1] = pin end end
                local i = 0
                return function() i = i + 1; return list[i] end
            end
            M.dataProviders, M.dataProviderEventsCount, M.pinTemplateTypes = {}, {}, {}
            -- Blizzard_WorldMap/Blizzard_WorldMap.lua:106 (OnLoad, forever 1.60.1): the quest log's width. Level 9 only (frames9).
            if not era then M.questLogWidth = 333 end -- measured (gap W22): Era 1.15.9.71313 has no questLogWidth, Forever 1.60.1.71309 reads 333
            -- Blizzard_WorldMap.lua:450 (OnLoad): the overlay frames an addon adds to; a map has none at first.
            -- Measured (gap W22): Era has no overlayFrames (nil); Forever has a table (11 entries, added by Blizzard's own map code: none here).
            if not era then M.overlayFrames = {} end
            return M
        end
        env.frames9 = { WorldMapFrame = newMap() }

        ------------------------------------------------------------ C_CurveUtil objects (#392)
        -- wiki: ScriptObject CurveObject, ColorCurveObject, CurveObjectBase (AddPoint, ClearPoints, Copy, Evaluate, GetPoint, GetPointCount,
        -- GetPoints, RemovePoint, SetPoints, SetToDefaults, GetType, SetType, HasSecretValues; EvaluateUnpacked on a color curve).
        -- The wiki gives no formulas: Evaluate interpolates linearly between the points sorted by x, holds the end values outside
        -- them, holds the earlier point's value for the Step type, and answers 0 (a color: transparent black) with no point
        -- (unmeasured, chosen, gap M7).
        local function curveType(name, fallback)
            local e = _G.Enum and _G.Enum.LuaCurveType
            return e and e[name] or fallback
        end
        local function makeCurve(isColor)
            local C = {}
            C.__index = C
            local c = setmetatable({ points = {}, curveType = curveType("Linear", 0) }, C)
            function C:AddPoint(x, y) self.points[#self.points + 1] = { x = x, y = y } end
            function C:ClearPoints() self.points = {} end
            function C:GetPointCount() return #self.points end
            function C:GetPoint(i) local p = self.points[i]; if p then return { x = p.x, y = p.y } end end
            function C:GetPoints()
                local out = {}
                for i, p in ipairs(self.points) do out[i] = { x = p.x, y = p.y } end
                return out
            end
            function C:RemovePoint(i) table.remove(self.points, i) end
            function C:SetPoints(points)
                self.points = {}
                for i, p in ipairs(points or {}) do self.points[i] = { x = p.x, y = p.y } end
            end
            function C:SetToDefaults() self.points = {}; self.curveType = curveType("Linear", 0) end
            function C:GetType() return self.curveType end
            function C:SetType(t) self.curveType = t end
            function C:HasSecretValues() return false end
            function C:Copy()
                local o = makeCurve(isColor)
                o:SetPoints(self.points); o:SetType(self.curveType)
                return o
            end
            local function parts(y)
                if not isColor then return { y } end
                local r, g, b, a = call(y, "GetRGBA")
                return { r or 0, g or 0, b or 0, a or 1 }
            end
            local function evaluate(self, x)
                local pts = {}
                for i, p in ipairs(self.points) do pts[i] = p end
                table.sort(pts, function(a, b) return a.x < b.x end)
                if #pts == 0 then return isColor and { 0, 0, 0, 0 } or { 0 } end
                if x <= pts[1].x then return parts(pts[1].y) end
                for i = 2, #pts do
                    local lo, hi = pts[i - 1], pts[i]
                    if x <= hi.x then
                        local a, b = parts(lo.y), parts(hi.y)
                        if x == hi.x then return b end -- Blizzard_AuraContainerShared promotes on exact matches.
                        if self.curveType == curveType("Step", -1) or hi.x == lo.x then return a end
                        local t = (x - lo.x) / (hi.x - lo.x)
                        local out = {}
                        for k = 1, #a do out[k] = a[k] + (b[k] - a[k]) * t end
                        return out
                    end
                end
                return parts(pts[#pts].y)
            end
            if isColor then
                function C:EvaluateUnpacked(x) return unpack(evaluate(self, x), 1, 4) end
                function C:Evaluate(x) return _G.CreateColor(unpack(evaluate(self, x), 1, 4)) end
            else
                function C:Evaluate(x) return evaluate(self, x)[1] end
            end
            return c
        end
        defs["C_CurveUtil.CreateCurve"] = function() return makeCurve(false) end
        defs["C_CurveUtil.CreateColorCurve"] = function() return makeCurve(true) end

        ------------------------------------------------------------ ScrollBox views (#392)
        -- Blizzard_SharedXML/Shared/Scroll/ScrollBoxView.lua (SetPanExtent, SetMaxPanExtent), ScrollBoxLinearView.lua (GetPanExtent;
        -- ScrollBoxLinearViewMixin and CreateScrollBoxLinearView for a ScrollBox with no data provider) and ScrollBoxTreeView.lua
        -- (ScrollBoxListTreeListViewMixin:Init(indent, top, bottom, left, right, spacing), SetElementIndent, GetElementIndent, indent 10).
        function View:SetPanExtent(panExtent) self.panExtent = panExtent end
        function View:SetMaxPanExtent(maxPanExtent) self.maxPanExtent = maxPanExtent end
        function View:GetPanExtent()
            local pan = self.panExtent
            if not pan and env.level9 and self.frames and self.frames[1] then pan = self:GetElementExtent() end
            if not pan then return 0 end
            local extent = pan + (self.padding and self.padding.spacing or 0)
            return self.maxPanExtent and math.min(extent, self.maxPanExtent) or extent
        end
        defs.CreateScrollBoxListTreeListView = function(...)
            return _G.CreateAndInitFromMixin(_G.ScrollBoxListTreeListViewMixin, ...)
        end
        defs.CreateScrollBoxListGridView = function(...)
            return _G.CreateAndInitFromMixin(_G.ScrollBoxListGridViewMixin, ...)
        end
        defs.CreateScrollBoxLinearView = function(top, bottom, left, right, spacing)
            local v = fromMixins(View)
            function v:GetPanExtent() return self.panExtent or 0 end
            v:SetPadding(top, bottom, left, right, spacing)
            return v
        end
        -- The census template lost the EditBox that ScrollingEditBoxTemplate makes inside its ScrollBox
        -- (Blizzard_SharedXML/Shared/Scroll/ScrollTemplates.xml:21-44: an EventEditBox, parentKey EditBox, multiLine, scrollable).
        local base = env.st and env.st.frames and env.st.frames.templates8
        local seb = base and base.ScrollingEditBoxTemplate
        if seb then
            local def = copyTable(seb)
            local box = def.children and def.children[1]
            if box and box.parentKey == "ScrollBox" and not box.children then
                box.children = { { type = "EditBox", parentKey = "EditBox", keyValues = { { "scrollable", "true", "boolean" } } } }
                env.templates9 = env.templates9 or {}
                env.templates9.ScrollingEditBoxTemplate = def
            end
        end

        -- SecureScrollTemplates.lua on Era and Forever. Older XML uses named children.
        defs.UIPanelScrollFrame_OnLoad = function(frame)
            local function child(parent, key)
                return rawget(parent, key) or _G[parent:GetName() .. key]
            end
            local bar = child(frame, "ScrollBar")
            bar:SetMinMaxValues(0, 0)
            bar:SetValue(0)
            frame.offset = 0
            local up, down = child(bar, "ScrollUpButton"), child(bar, "ScrollDownButton")
            up:Disable()
            down:Disable()
            if frame.scrollBarHideable then
                bar:Hide()
                up:Hide()
                down:Hide()
            else
                up:Show()
                down:Show()
            end
            if frame.noScrollThumb then child(bar, "ThumbTexture"):Hide() end
        end

        -- SecureUIPanelTemplates.lua on Era and Forever.
        local function panelTexture(button, state)
            local path = "Interface\\Buttons\\UI-Panel-Button-" .. state
            button.Left:SetTexture(path)
            button.Middle:SetTexture(path)
            button.Right:SetTexture(path)
        end
        defs.UIPanelButton_OnLoad = function(b) if not b:IsEnabled() then panelTexture(b, "Disabled") end end
        defs.UIPanelButton_OnDisable = function(b) panelTexture(b, "Disabled") end
        defs.UIPanelButton_OnEnable = function(b) panelTexture(b, "Up") end
        defs.UIPanelButton_OnMouseDown = function(b) if b:IsEnabled() then panelTexture(b, "Down") end end
        defs.UIPanelButton_OnMouseUp = function(b) if b:IsEnabled() then panelTexture(b, "Up") end end
        defs.UIPanelButton_OnShow = defs.UIPanelButton_OnMouseUp

        ------------------------------------------------------------ ItemButton (fix/l9-idle2)
        ------------------------------------------------------------ ChatFrame hash tables
        -- Blizzard_ChatFrameBase/Shared/SlashCommandsRegistry.lua makes hash_SlashCmdList, hash_EmoteTokenList and hash_ChatTypeInfoList
        -- empty; ChatFrameUtil.lua ImportAllListsToHash fills hash_ChatTypeInfoList with the upper-cased text of each SLASH_<key><n>
        -- of every ChatTypeInfo type and slash command (tag -> key), and ImportEmoteTokensToHash maps the upper-cased EMOTE<i>_CMD<j> to
        -- EMOTE<i>_TOKEN up to MAXEMOTEINDEX (forever 1.60.1, classic_era 1.15.9). The census has the strings but not these tables; the
        -- harness calls this after the strings are in (H.level8). OPie reads hash_ChatTypeInfoList at load. The slash commands an
        -- addon registers later are not added: the game imports them when the chat edit box parses a line.
        env.after9 = function()
            local g = _G
            if g.EventRegistry and g.EventRegistry.RegisterFrameEvent == ER.RegisterFrameEvent then ER = g.EventRegistry end
            local map = rawget(g, "WorldMapFrame")
            if map and map.OnEvent == env.frames9.WorldMapFrame.OnEvent then
                for _, script in ipairs({ "OnEvent", "OnShow", "OnHide" }) do map:SetScript(script, map[script]) end
            end
            if rawget(g, "hash_SlashCmdList") == nil then rawset(g, "hash_SlashCmdList", {}) end
            if rawget(g, "hash_ChatTypeInfoList") == nil then
                local hash = {}
                for name, value in pairs(g) do
                    if type(name) == "string" and type(value) == "string" then
                        local key = name:match("^SLASH_(.+)%d+$")
                        if key then hash[value:upper()] = key end
                    end
                end
                rawset(g, "hash_ChatTypeInfoList", hash)
            end
            if rawget(g, "hash_EmoteTokenList") == nil then
                local hash = {}
                for i = 1, tonumber(rawget(g, "MAXEMOTEINDEX")) or 0 do
                    local token = rawget(g, "EMOTE" .. i .. "_TOKEN")
                    local j = 1
                    local cmd = rawget(g, "EMOTE" .. i .. "_CMD" .. j)
                    while token and cmd do
                        hash[cmd:upper()] = token
                        j = j + 1
                        cmd = rawget(g, "EMOTE" .. i .. "_CMD" .. j)
                    end
                end
                rawset(g, "hash_EmoteTokenList", hash)
            end
        end

        ------------------------------------------------------------ NineSlicePanelMixin (fix/l9-idle2)
        -- Blizzard_SharedXML/NineSlice.lua (forever 1.60.1; classic_era 1.15.9 alike): NineSlicePanelMixin:OnLoad applies the layout
        -- named by self.layoutType (or the parent's) with NineSliceUtil.ApplyLayout, which makes one texture per piece, in the order
        -- TopLeftCorner, TopRightCorner, BottomLeftCorner, BottomRightCorner, TopEdge, BottomEdge, LeftEdge, RightEdge, Center, and keeps
        -- each as container[pieceName]. Fill missing census fields only. Each client owns mutable layout tables.
        local layouts = env.st and env.st.surface and env.st.surface.sliceLayouts
        if layouts and _G.NineSliceLayouts then
            for name, data in pairs(layouts) do
                local row = _G.NineSliceLayouts[name]
                if type(row) == "table" then
                    for key, value in pairs(data) do
                        if row[key] == nil then row[key] = copyTable(value) end
                    end
                end
            end
        end
        local PIECES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge",
            "LeftEdge", "RightEdge", "Center" }
        defs["NineSlicePanelMixin.OnLoad"] = function(self)
            local layoutType = self.layoutType
            if layoutType == nil and type(self.GetParent) == "function" then
                local parent = self:GetParent()
                layoutType = type(parent) == "table" and rawget(parent, "layoutType") or nil
            end
            if layoutType == nil then return end
            local n = _G.NineSliceUtil
            local layout = n and n.GetLayout and n.GetLayout(layoutType)
            if layout then
                for _, name in ipairs(PIECES) do
                    if layout[name] then
                        local parent = call(self, "GetParent")
                        local kit = self.layoutTextureKit or (parent and parent[self.atlasKey or "layoutTextureKit"])
                        n.ApplyLayout(self, layout, kit)
                        return
                    end
                end
            end
            for _, name in ipairs(PIECES) do
                if rawget(self, name) == nil then
                    rawset(self, name, self:CreateTexture(nil, "BORDER"))
                end
            end
        end
        -- Source layouts may be absent or empty when the client XML has not initialized them.
        if env.st and env.st.installedFrom["NineSlicePanelMixin.OnLoad"] == "blizzard-ui" then
            local onLoad = _G.NineSlicePanelMixin.OnLoad
            _G.NineSlicePanelMixin.OnLoad = function(self)
                onLoad(self)
                for _, name in ipairs(PIECES) do if rawget(self, name) then return end end
                defs["NineSlicePanelMixin.OnLoad"](self)
            end
        end
        nineSliceLayouts(env.panelDefs, era, PIECES)
        defs["NineSliceUtil.GetNineSlicePiece"] = function(container, pieceName)
            if type(container) ~= "table" then return nil end
            local p = rawget(container, pieceName)
            if p ~= nil then return p end
            local ns = rawget(container, "NineSlice")
            if type(ns) == "table" then return rawget(ns, pieceName) end
            return nil
        end
        defs["ProxyUtil.CreateProxyDirectory"] = function()
            local dir = setmetatable({}, { __mode = "k" })
            return dir
        end
        -- ProxyUtil.lua keeps a strong reference without returning the target.
        local function retain(obj)
            return function() local _ = obj end
        end
        defs["ProxyUtil.SetPrivateReference"] = function(proxy, obj) proxy.private = retain(obj) end
        defs["ProxyUtil.ReleasePrivateReference"] = function(proxy) proxy.private = nil end
        defs["ProxyUtil.CreateProxy"] = function(directory, target, proxyMixin)
            if proxyMixin == nil then return setmetatable({private=retain(directory)}, target) end
            local proxy = setmetatable({}, proxyMixin)
            if type(directory) == "table" then directory[proxy] = target end
            return proxy
        end
        defs["ProxyConvertableMixin.Init"] = function(self, proxy, dir)
            self.proxy = proxy
            if type(dir) == "table" and proxy ~= nil then dir[proxy] = self end
            self._proxyTags = self._proxyTags or {}
            return self._proxyTags
        end
        defs["ProxyConvertablePrivateMixin.Init"] = defs["ProxyConvertableMixin.Init"]
        defs["ProxyConvertableMixin.ToProxy"] = function(self)
            return self.proxy
        end
        defs["ProxyUtil.CreateProxyMixin"] = function(directory, targetMixin, funcs)
            local proxyMixin = {}
            for _, fnName in ipairs(funcs or {}) do
                local fn = type(targetMixin) == "table" and targetMixin[fnName]
                proxyMixin[fnName] = function(self, ...)
                    local target = directory and directory[self]
                    if target and type(fn) == "function" then return fn(target, ...) end
                end
            end
            return proxyMixin
        end
        -- SharedXMLBase/FrameFactory.lua. Intrinsic frame types use separate buckets.
        defs.CreateFrameFactory = function()
            local cache, pools = _G.CreateTemplateInfoCache(), _G.CreateFramePoolCollection()
            local factory = { templateInfoCache = cache, poolCollection = pools }
            function factory:GetTemplateInfoCache() return cache end
            function factory:GetNumActive() return pools:GetNumActive() end
            function factory:Create(parent, key, reset)
                local info = cache:GetTemplateInfo(key)
                local kind, template, bucket = key, "", key
                if info then kind, template, bucket = info.type, key, nil end
                local pool = pools:GetOrCreatePool(kind, parent, template, reset, nil, bucket)
                local frame, fresh = pool:Acquire()
                if not frame then error("FrameFactoryMixin: Failed to create a frame for "..tostring(key)) end
                return frame, fresh, info
            end
            function factory:Release(f) pools:Release(f) end
            function factory:ReleaseAll() pools:ReleaseAll() end
            return factory
        end
        defs["SecureTypes.CreateSecureNumber"] = function(initial)
            local val = tonumber(initial) or 0
            return {
                GetValue = function() return val end,
                SetValue = function(_, v) val = tonumber(v) or 0 end,
                Add = function(_, v) val = val + (tonumber(v) or 0) end,
                Equals = function(_, v) return val == v end,
            }
        end
        defs["SecureTypes.CreateSecureArray"] = function()
            return {}
        end
        defs["ColorManager.GetFormattedStringForItemQuality"] = function(text, quality)
            return tostring(text or "")
        end

        ------------------------------------------------------------ ScrollFrameTemplate
        -- Blizzard_SharedXML/SecureUIPanelTemplates.lua ScrollFrame_OnLoad and Shared/Scroll/ScrollUtil.lua
        -- InitScrollFrameWithScrollBar (forever 1.60.1): the template's OnLoad makes the ScrollBar and the frame gets GetPanExtent and
        -- SetPanExtent (30 at first). Leatrix_Maps calls scrollFrame:SetPanExtent(rowHeight). Nothing is laid out.
        defs["ScrollUtil.InitScrollFrameWithScrollBar"] = function(scrollFrame, scrollBar)
            scrollFrame.scrollBar = scrollBar
            scrollFrame.GetPanExtent = function(self) return self.panExtent end
            scrollFrame.SetPanExtent = function(self, panExtent) self.panExtent = panExtent end
            scrollFrame:SetPanExtent(30)
        end
        defs.ScrollFrame_OnLoad = function(self)
            if self.noScrollBar then return end
            local bar = _G.CreateFrame("EventFrame", nil, self, self.scrollBarTemplate or _G.SCROLL_FRAME_SCROLL_BAR_TEMPLATE)
            self.ScrollBar = bar
            _G.ScrollUtil.InitScrollFrameWithScrollBar(self, bar)
        end

        ------------------------------------------------------------ BackdropTemplateMixin
        -- Blizzard_SharedXML/Backdrop.lua. Apply each piece through the client or packaged
        -- mixin, keeping colors and the legacy default edge size even without a renderer.
        local BD = {}
        local function hasInfo(info) return type(info) == "table" and (info.edgeFile or info.bgFile) end
        function BD:OnBackdropLoaded()
            if self.backdropInfo then
                if not hasInfo(self.backdropInfo) then self.backdropInfo = nil; return end
                self:ApplyBackdrop()
                local r, g, b = 1, 1, 1
                if self.backdropColor then r, g, b = self.backdropColor:GetRGB() end
                self:SetBackdropColor(r, g, b, self.backdropColorAlpha or 1)
                r, g, b = 1, 1, 1
                if self.backdropBorderColor then r, g, b = self.backdropBorderColor:GetRGB() end
                self:SetBackdropBorderColor(r, g, b, self.backdropBorderColorAlpha or 1)
            end
        end
        function BD:GetEdgeSize()
            local size = self.backdropInfo.edgeSize
            return size and size > 0 and size or 39
        end
        function BD:HasBackdropInfo(info) return self.backdropInfo == info end
        function BD:ClearBackdrop()
            if not self.backdropInfo then return end
            for _, name in ipairs(PIECES) do
                local piece = rawget(self, name)
                if piece then piece:SetTexture(nil) end
            end
            self.backdropInfo, self.ctBackdropColor, self.ctBackdropBorderColor = nil, nil, nil
        end
        function BD:ApplyBackdrop()
            local info = self.backdropInfo
            if type(self.CreateTexture) == "function" and type(info) == "table" then
                -- The background reaches under the edge pieces, up to the insets.
                local center = { layer = "BACKGROUND", x = 0, y = 0, x1 = 0, y1 = 0 }
                if info.bgFile then
                    local edge, inset = self:GetEdgeSize(), info.insets or {}
                    center.x, center.y = (inset.left or 0) - edge, edge - (inset.top or 0)
                    center.x1, center.y1 = edge - (inset.right or 0), (inset.bottom or 0) - edge
                end
                local layout = { Center = center, setupPieceVisualsFunction = _G.BackdropTemplateMixin.SetupPieceVisuals }
                for _, name in ipairs(PIECES) do layout[name] = layout[name] or {} end
                _G.NineSliceUtil.ApplyLayout(self, layout)
                self:SetupTextureCoordinates()
            end
            self:SetBackdropColor(1, 1, 1, 1)
            self:SetBackdropBorderColor(1, 1, 1, 1)
        end
        function BD:SetBackdrop(info)
            if info then
                if self:HasBackdropInfo(info) then return end
                if not hasInfo(info) then self:ClearBackdrop(); return end
                self.backdropInfo = info
                self:ApplyBackdrop()
            else
                self:ClearBackdrop()
            end
        end
        function BD:GetBackdrop()
            local info = self.backdropInfo
            if not info then return nil end
            info = copyTable(info)
            info.bgFile = info.bgFile or ""
            info.edgeFile = info.edgeFile or ""
            if info.tile == nil then info.tile = false end
            if info.tileSize == nil then info.tileSize = 0 end
            if info.tileEdge == nil then info.tileEdge = true end
            info.edgeSize = info.edgeSize or self:GetEdgeSize()
            info.insets = info.insets or {}
            for _, side in ipairs({ "left", "right", "top", "bottom" }) do info.insets[side] = info.insets[side] or 0 end
            return info
        end
        function BD:SetBackdropColor(r, g, b, a)
            if not self.backdropInfo then return end
            if self.Center then self.Center:SetVertexColor(r, g, b, a or 1)
            else self.ctBackdropColor = { r, g, b, a or 1 } end
        end
        function BD:GetBackdropColor()
            if self.backdropInfo and self.Center then return self.Center:GetVertexColor() end
            local c = self.backdropInfo and self.ctBackdropColor
            if c then return unpack(c, 1, 4) end
        end
        function BD:SetBackdropBorderColor(r, g, b, a)
            if not self.backdropInfo then return end
            self.ctBackdropBorderColor = { r, g, b, a or 1 }
            for _, name in ipairs(PIECES) do
                if name ~= "Center" and self[name] then self[name]:SetVertexColor(r, g, b, a or 1) end
            end
        end
        function BD:GetBackdropBorderColor()
            if not self.backdropInfo then return end
            for _, name in ipairs(PIECES) do
                if name ~= "Center" and self[name] then return self[name]:GetVertexColor() end
            end
            local c = self.backdropInfo and self.ctBackdropBorderColor
            if c then return unpack(c, 1, 4) end
        end
        defs.BackdropTemplateMixin = BD

        ------------------------------------------------------------ Menu and MenuUtil
        -- Blizzard_Menu/MenuUtil.lua (CreateRootMenuDescription, CreateContextMenu, the Create* inserters, GetElementText, SetElementText,
        -- TraverseMenu, GetSelections) and Blizzard_Menu/Menu.lua (Menu.CreateRootMenuDescription, PopulateDescription, ModifyMenu).
        -- Retain the recorded element list for offline assertions while a context menu is open.
        local Desc = {}
        Desc.__index = function(t, k)
            if Desc[k] ~= nil then return Desc[k] end
            if type(k) == "string" and k:match("^%u") then return noop end
        end
        local function newDesc(kind, text, fields)
            local d = setmetatable({ kind = kind, text = text, elements = {}, initializers = {} }, Desc)
            for k, v in pairs(fields or {}) do d[k] = v end
            local enter = d.onEnter
            if enter then
                d.onEnter = nil
                d:SetOnEnter(function() enter(fields.data) end)
            end
            return d
        end
        function Desc:Insert(child) self.elements[#self.elements + 1] = child; return child end
        function Desc:EnumerateElementDescriptions() return ipairs(self.elements) end
        function Desc:AddInitializer(fn) self.initializers[#self.initializers + 1] = fn end
        function Desc:IsSelected() return type(self.isSelected) == "function" and self.isSelected(self.data) and true or false end
        local inserters = {
            CreateTitle = function(text) return newDesc("title", text) end,
            CreateButton = function(text, callback, data) return newDesc("button", text, { callback = callback, data = data }) end,
            CreateCheckbox = function(text, isSelected, setSelected, data) return newDesc("checkbox", text, { isSelected = isSelected, setSelected = setSelected, data = data, defaultResponse = _G.MenuResponse.Refresh }) end,
            CreateRadio = function(text, isSelected, setSelected, data) return newDesc("radio", text, { isSelected = isSelected, setSelected = setSelected, data = data }) end,
            CreateHighlightRadio = function(text, isSelected, setSelected, data, onEnter) return newDesc("radio", text, { isSelected = isSelected, setSelected = setSelected, data = data, onEnter = onEnter }) end,
            CreateColorSwatch = function(text, callback, colorInfo) return newDesc("colorSwatch", text, { callback = callback, colorInfo = colorInfo, data = colorInfo }) end,
            CreateDivider = function() return newDesc("divider") end,
            CreateSpacer = function(extent) return newDesc("spacer", nil, { extent = extent }) end,
            CreateFrame = function(initializer, data) return newDesc("frame", nil, { initializers = { initializer }, data = data }) end,
            CreateTemplate = function(template, initializer, data) return newDesc("template", nil, { template = template, initializers = { initializer }, data = data }) end,
        }
        menuActions(defs, Desc, newDesc, inserters, era, env.st)
        for key, make in pairs(inserters) do
            Desc[key] = function(self, ...) return self:Insert(make(...)) end
        end
        local modifiers, generated = {}, {} -- Menu.ModifyMenu callbacks and latest descriptions by tag
        local function populate(generator, owner, description, ...)
            local ok, err = xpcall(generator, noteError, owner, description, ...)
            if not ok then soft(err) end
            local tag = description.tag
            if tag then generated[tag] = { owner, description } end
            if tag and modifiers[tag] then
                for _, callback in ipairs(modifiers[tag]) do
                    local cok, cerr = xpcall(callback, noteError, owner, description, description.contextData)
                    if not cok then soft(cerr) end
                end
            end
        end
        defs["Menu.CreateRootMenuDescription"] = function(menuMixin) return newDesc("root", nil, { menuMixin = menuMixin }) end
        defs["Menu.CreateMenuElementDescription"] = function() return newDesc("element") end
        defs["Menu.PopulateDescription"] = populate
        defs["Menu.ModifyMenu"] = function(tag, callback)
            assert(type(tag) == "string")
            local last = generated[tag]
            if last then callback(last[1], last[2], last[2].contextData) end
            modifiers[tag] = modifiers[tag] or {}
            local list = modifiers[tag]
            local function invoke(...) callback(...) end
            table.insert(list, invoke)
            return { Unregister = function()
                for i, fn in ipairs(list) do if fn == invoke then table.remove(list, i); break end end
            end }
        end
        -- Blizzard_Menu/MenuUtil.lua sets the window before calling the initializer. A stale leave must not hide another owner's tooltip.
        defs["MenuUtil.ShowTooltipEx"] = function(owner, tip, initialize, ...)
            tip:SetOwner(owner, "ANCHOR_RIGHT")
            local window = owner:GetWindow()
            tip:SetWindow(window)
            initialize(tip, ...)
            tip:Show()
        end
        defs["MenuUtil.HideTooltipEx"] = function(owner, tip)
            if tip:GetOwner() == owner then tip:Hide() end
        end
        -- Blizzard_Deprecated/Mainline/Deprecated_12_0_7.lua. H.level8 only installs the wrappers where the census found them.
        defs["MenuUtil.ShowTooltip"] = function(owner, initialize, ...)
            _G.MenuUtil.ShowTooltipEx(owner, _G.GetAppropriateTooltip(), initialize, ...)
        end
        defs["MenuUtil.HideTooltip"] = function(owner)
            _G.MenuUtil.HideTooltipEx(owner, _G.GetAppropriateTooltip())
        end
        defs["MenuUtil.CreateRootMenuDescription"] = function(menuMixin) return newDesc("root", nil, { menuMixin = menuMixin }) end
        for key, make in pairs(inserters) do defs["MenuUtil." .. key] = make end
        defs["MenuUtil.SetElementText"] = function(description, text) description.text = text end
        defs["MenuUtil.GetElementText"] = function(description) return description.text end
        defs["MenuUtil.CreateContextMenu"] = function(ownerRegion, generator, ...)
            ownerRegion = ownerRegion or _G.GetAppropriateTopLevelParent()
            local description = newDesc("root", nil, { menuMixin = ownerRegion.menuMixin or _G.MenuVariants.GetDefaultContextMenuMixin() })
            populate(generator, ownerRegion, description, ...)
            return _G.Menu.GetManager():OpenContextMenu(ownerRegion, description)
        end
        local function traverse(description, op, condition)
            if condition == nil or condition(description) then
                if op(description) then return true end
            end
            for _, child in description:EnumerateElementDescriptions() do
                if traverse(child, op, condition) then return true end
            end
            return false
        end
        defs["MenuUtil.TraverseMenu"] = function(description, op, condition)
            for _, child in description:EnumerateElementDescriptions() do
                if traverse(child, op, condition) then return true end
            end
            return false
        end
        defs["MenuUtil.GetSelections"] = function(description, condition)
            local out = {}
            local function visit(d)
                if (condition == nil or condition(d)) and d:IsSelected() then out[#out + 1] = d end
                for _, child in d:EnumerateElementDescriptions() do visit(child) end
            end
            for _, child in description:EnumerateElementDescriptions() do visit(child) end
            return out
        end

        defs["MenuUtil.HookTooltipScripts"] = function(owner, callback)
            local tip = GetAppropriateTooltip()
            local enter, leave = owner:GetScript("OnEnter") or noop, owner:GetScript("OnLeave") or noop
            owner:SetScript("OnEnter", function(...)
                tip:SetOwner(owner, "ANCHOR_RIGHT")
                enter(...)
                callback(tip)
                tip:Show()
            end)
            owner:SetScript("OnLeave", function(...)
                leave(...)
                callback(tip)
                tip:Hide()
            end)
        end

        ------------------------------------------------------------ AnchorUtil
        -- Blizzard_SharedXMLBase/AnchorUtil.lua (AnchorMixin, CreateAnchor, GridLayoutMixin, AnchorUtil.*), era and forever.
        local AM = {}
        function AM:Init(point, relativeTo, relativePoint, x, y) self:Set(point, relativeTo, relativePoint, x, y) end
        function AM:Set(point, relativeTo, relativePoint, x, y)
            self.point, self.relativeTo, self.relativePoint, self.x, self.y = point, relativeTo, relativePoint, x, y
        end
        function AM:SetRelativeTo(relativeTo) self.relativeTo = relativeTo end
        function AM:SetOffsets(x, y) self.x, self.y = x, y end
        function AM:SetFromPoint(region, pointIndex) self:Set(region:GetPoint(pointIndex)) end
        function AM:Get() return self.point or "TOPLEFT", self.relativeTo, self.relativePoint or "TOPLEFT", self.x or 0, self.y or 0 end
        function AM:GetRelativeTo() return self.relativeTo end
        function AM:SetPoint(region, clearAllPoints)
            if clearAllPoints then region:ClearAllPoints() end
            region:SetPoint(self:Get())
        end
        function AM:SetPointWithExtraOffset(region, clearAllPoints, extraOffsetX, extraOffsetY)
            if clearAllPoints then region:ClearAllPoints() end
            local point, relativeTo, relativePoint, x, y = self:Get()
            region:SetPoint(point, relativeTo, relativePoint, x + extraOffsetX, y + extraOffsetY)
        end
        local function createAnchor(point, relativeTo, relativePoint, x, y)
            return createInit(AM, point, relativeTo, relativePoint or point, x or 0, y or 0)
        end
        local GLM = {}
        GLM.Direction = {
            TopLeftToBottomRight = { x = 1, y = -1, point = "TOPLEFT", relativePoint = "TOPRIGHT" },
            TopRightToBottomLeft = { x = -1, y = -1, point = "TOPRIGHT", relativePoint = "TOPLEFT" },
            BottomLeftToTopRight = { x = 1, y = -1, point = "BOTTOMLEFT", relativePoint = "BOTTOMRIGHT" },
            BottomRightToTopLeft = { x = -1, y = 1, point = "BOTTOMRIGHT", relativePoint = "BOTTOMLEFT" },
            TopLeftToBottomRightVertical = { x = 1, y = -1, isVertical = true, point = "TOPLEFT", relativePoint = "TOPRIGHT" },
            TopRightToBottomLeftVertical = { x = -1, y = -1, isVertical = true, point = "TOPRIGHT", relativePoint = "TOPLEFT" },
            BottomLeftToTopRightVertical = { x = 1, y = 1, isVertical = true, point = "BOTTOMLEFT", relativePoint = "BOTTOMRIGHT" },
            BottomRightToTopLeftVertical = { x = -1, y = 1, isVertical = true, point = "BOTTOMRIGHT", relativePoint = "BOTTOMLEFT" },
            LeftToRight = { x = 1, y = 0, point = "LEFT", relativePoint = "RIGHT" },
            RightToLeft = { x = -1, y = 0, point = "RIGHT", relativePoint = "LEFT" },
            TopToBottom = { x = 0, y = 1, isVertical = true, point = "TOP", relativePoint = "BOTTOM" },
            BottomToTop = { x = 0, y = -1, isVertical = true, point = "BOTTOM", relativePoint = "TOP" },
        }
        if env.st then env.st.gridDirections = GLM.Direction end
        function GLM:Init(direction, stride, paddingX, paddingY, horizontalSpacing, verticalSpacing)
            self.direction = direction or GLM.Direction.TopLeftToBottomRight
            self.stride, self.paddingX, self.paddingY = stride or 1, paddingX or 0, paddingY or 0
            self.horizontalSpacing, self.verticalSpacing = horizontalSpacing, verticalSpacing
        end
        function GLM:SetCustomOffsetFunction(fn) self.customOffsetFunction = fn end
        function GLM:GetCustomOffset(row, col)
            if self.customOffsetFunction then return self.customOffsetFunction(row, col) end
            return 0, 0
        end
        defs.AnchorMixin, defs.GridLayoutMixin, defs.CreateAnchor = AM, GLM, createAnchor
        defs["AnchorUtil.CreateAnchor"] = createAnchor
        defs["AnchorUtil.CreateGridLayout"] = function(...) return createInit(GLM, ...) end
        defs["AnchorUtil.CreateAnchorFromPoint"] = function(region, pointIndex)
            local anchor = createAnchor()
            anchor:SetFromPoint(region, pointIndex)
            return anchor
        end
        defs["AnchorUtil.GridLayout"] = function(frames, initialAnchor, layout)
            if #frames <= 0 then return end
            local width = layout.horizontalSpacing or frames[1]:GetWidth()
            local height = layout.verticalSpacing or frames[1]:GetHeight()
            local direction = layout.direction
            for i, frame in ipairs(frames) do
                local row = floor((i - 1) / layout.stride) + 1
                local col = (i - 1) % layout.stride + 1
                if direction.isVertical then row, col = col, row end
                local customX, customY = layout:GetCustomOffset(row, col)
                local x = (col - 1) * (width + layout.paddingX) * direction.x + customX
                local y = (row - 1) * (height + layout.paddingY) * direction.y + customY
                initialAnchor:SetPointWithExtraOffset(frame, true, x, y)
            end
        end
        defs["AnchorUtil.ChainLayout"] = function(frames, initialAnchor, layout, resetAnchorOffsetsAfterInitialAnchor)
            local anchor = createAnchor(initialAnchor:Get())
            for _, frame in ipairs(frames) do
                anchor:SetPoint(frame)
                local _, _, _, x, y = anchor:Get()
                if resetAnchorOffsetsAfterInitialAnchor then x, y = 0, 0 end
                if layout then x = layout.horizontalSpacing or x; y = layout.verticalSpacing or y end
                local direction = (layout and layout.direction) or GLM.Direction.LeftToRight
                anchor:Set(direction.point, frame, direction.relativePoint, x, y)
            end
        end

        ------------------------------------------------------------ Spell
        -- Blizzard_ObjectAPI/Classic/Spell.lua (era) and Mainline/Spell.lua (forever): Spell:CreateFromSpellID and SpellMixin. Spell data is
        -- always cached offline, so ContinueOnSpellLoad calls back at once, as it does for cached data. The name comes from the
        -- harvested spells (C_Spell.GetSpellName, or GetSpellInfo where the client has no C_Spell.GetSpellName).
        local SM = {}
        function SM:SetSpellID(spellID) self:Clear(); self.spellID = spellID end
        function SM:GetSpellID() return self.spellID end
        function SM:Clear() self.spellID = nil end
        function SM:IsSpellEmpty()
            local id = self:GetSpellID()
            local exists = _G.C_Spell and _G.C_Spell.DoesSpellExist
            return not id or not (type(exists) == "function" and exists(id))
        end
        function SM:IsSpellDataCached() return true end
        function SM:GetSpellName()
            local id = self:GetSpellID()
            local c = _G.C_Spell
            if type(c) == "table" and type(c.GetSpellName) == "function" then return (c.GetSpellName(id)) end
            if type(_G.GetSpellInfo) == "function" then return (_G.GetSpellInfo(id)) end
        end
        -- fix/final-regress: the rest of SpellMixin (Blizzard_ObjectAPI Mainline/Spell.lua, Classic/Spell.lua): each reads the spell's data
        -- through C_Spell, or the global function on a client without it; nil where the client has neither.
        local function spellData(self, cname, gname)
            local id = self:GetSpellID()
            local c = _G.C_Spell
            if type(c) == "table" and type(c[cname]) == "function" then return (c[cname](id)) end
            if type(_G[gname]) == "function" then return (_G[gname](id)) end
        end
        function SM:GetSpellTexture() return spellData(self, "GetSpellTexture", "GetSpellTexture") end
        function SM:GetSpellSubtext() return spellData(self, "GetSpellSubtext", "GetSpellSubtext") end
        function SM:GetSpellDescription() return spellData(self, "GetSpellDescription", "GetSpellDescription") end
        function SM:IsDataEvictable() return true end
        function SM:IsRecordDataCached() return self:IsSpellDataCached() end
        function SM:ContinueWithCancelOnRecordLoad(callback) return self:ContinueWithCancelOnSpellLoad(callback) end
        function SM:ContinueOnSpellLoad(callback)
            if type(callback) ~= "function" or self:IsSpellEmpty() then error("Usage: NonEmptySpell:ContinueOnLoad(callbackFunction)", 2) end
            callback()
        end
        function SM:ContinueWithCancelOnSpellLoad(callback)
            if type(callback) ~= "function" or self:IsSpellEmpty() then error("Usage: NonEmptySpell:ContinueWithCancelOnSpellLoad(callbackFunction)", 2) end
            callback()
            return noop
        end
        defs.SpellMixin = SM
        defs["Spell.CreateFromSpellID"] = function(_, spellID)
            local spell = fromMixins(SM)
            spell:SetSpellID(spellID)
            return spell
        end

        ------------------------------------------------------------ Blizzard Lua helpers (feat/l9-helpers)
        -- Small ports of the helpers addons call most. Nothing is drawn: a frame method this block calls is skipped when the frame lacks it.
        -- getglobal, setglobal: Blizzard_Deprecated/Shared/Deprecated_12_1_0.lua (_G[var] and _G[var] = val; the wiki lists both as Lua 5.0 era aliases).
        defs.getglobal = function(var) return _G[var] end
        defs.setglobal = function(var, value) _G[var] = value end

        -- FauxScrollFrame_*: Blizzard_SharedXML/SecureScrollTemplates.lua (era and forever, deprecated). The child frames are looked up as the
        -- source does, by the frame's name (FooScrollBar, FooScrollChildFrame, FooScrollBarScrollUpButton); a missing child is skipped.
        local function fauxChildren(frame)
            local name = call(frame, "GetName")
            local bar = (name and _G[name .. "ScrollBar"]) or (type(frame) == "table" and rawget(frame, "ScrollBar")) or nil
            local barName = call(bar, "GetName")
            return bar, name and _G[name .. "ScrollChildFrame"] or nil,
                barName and _G[barName .. "ScrollUpButton"] or nil, barName and _G[barName .. "ScrollDownButton"] or nil
        end
        defs.FauxScrollFrame_GetChildFrames = fauxChildren
        defs.FauxScrollFrame_Update = function(frame, numItems, numToDisplay, buttonHeight, button, smallWidth, bigWidth, highlightFrame,
                smallHighlightWidth, bigHighlightWidth, alwaysShowScrollBar)
            if type(frame) == "table" and frame.offset == nil then frame.offset = 0 end
            local bar, child, up, down = fauxChildren(frame)
            local showScrollBar
            if numItems > numToDisplay or alwaysShowScrollBar then
                call(frame, "Show"); showScrollBar = 1
            else
                call(bar, "SetValue", 0); call(frame, "Hide")
            end
            if call(frame, "IsShown") == true then
                local frameHeight, childHeight = 0, 0
                if numItems > 0 then
                    frameHeight = math.max((numItems - numToDisplay) * buttonHeight, 0)
                    childHeight = numItems * buttonHeight
                    call(child, "Show")
                else
                    call(child, "Hide")
                end
                call(bar, "SetMinMaxValues", 0, math.max((numItems - numToDisplay) * buttonHeight, 0))
                call(bar, "SetValueStep", buttonHeight)
                call(bar, "SetStepsPerPage", numToDisplay - 1)
                call(child, "SetHeight", childHeight)
                local value = call(bar, "GetValue")
                if type(value) ~= "number" then value = 0 end
                call(up, value == 0 and "Disable" or "Enable")
                call(down, (value - frameHeight) == 0 and "Disable" or "Enable")
                if highlightFrame then call(highlightFrame, "SetWidth", smallHighlightWidth) end
                if button then for i = 1, numToDisplay do call(_G[button .. i], "SetWidth", smallWidth) end end
            else
                if highlightFrame then call(highlightFrame, "SetWidth", bigHighlightWidth) end
                if button then for i = 1, numToDisplay do call(_G[button .. i], "SetWidth", bigWidth) end end
            end
            return showScrollBar
        end
        defs.FauxScrollFrame_OnVerticalScroll = function(self, value, itemHeight, updateFunction)
            call((fauxChildren(self)), "SetValue", value)
            self.offset = math.floor((value / itemHeight) + 0.5)
            if updateFunction then updateFunction(self) end
        end
        defs.FauxScrollFrame_GetOffset = function(frame) return frame.offset or 0 end
        defs.FauxScrollFrame_SetOffset = function(frame, offset) frame.offset = offset end

        -- MouseIsOver (era): region:IsMouseOver(top, bottom, left, right). The mouse is never over a region offline, so an unmodeled
        -- IsMouseOver answers false (unmeasured, chosen, gap W17).
        defs.MouseIsOver = function(region, topOffset, bottomOffset, leftOffset, rightOffset)
            return call(region, "IsMouseOver", topOffset, bottomOffset, leftOffset, rightOffset) == true
        end
        -- CloseSpecialWindows: Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua (hides each shown frame named in UISpecialFrames).
        defs.CloseSpecialWindows = function()
            local found
            for _, value in pairs(_G.UISpecialFrames or {}) do
                local frame = _G[value]
                if frame and call(frame, "IsShown") == true then call(frame, "Hide"); found = 1 end
            end
            return found
        end
        -- Blizzard_ChatFrameUtil/Blizzard_ChatFrameUtil.lua. The sold and removed messages differ by client.
        defs["ChatFrameUtil.GetAuctionHouseNotificationText"] = function(kind, arg)
            local notice = _G.Enum.AuctionHouseNotification
            if kind == notice.BidPlaced then return _G.ERR_AUCTION_BID_PLACED end
            if kind == notice.AuctionRemoved then return _G.ERR_AUCTION_REMOVED end
            if kind == notice.AuctionWon then return _G.ERR_AUCTION_WON_S:format(arg) end
            if kind == notice.AuctionOutbid then return _G.ERR_AUCTION_OUTBID_S:format(arg) end
            if kind == notice.AuctionSold then return _G.ERR_AUCTION_SOLD_S:format(arg) end
            if kind == notice.AuctionExpired then return _G.ERR_AUCTION_EXPIRED_S:format(arg) end
            return ""
        end
        -- Blizzard_SharedXML/{Classic,Mainline}/UIDropDownMenu.lua. Keep
        -- dropDownButtons for older fixtures alongside the visible lists.
        local DD_PADDING = 25 -- UIDROPDOWNMENU_DEFAULT_WIDTH_PADDING
        local function ddChild(frame, key)
            local name = call(frame, "GetName")
            return (name and _G[name .. key]) or (type(frame) == "table" and rawget(frame, key)) or nil
        end
        local late = env.panelDefs
        function late.UIDropDownMenu_SetAnchor(frame, x, y, point, relative, relativePoint)
            frame.xOffset, frame.yOffset, frame.point = x, y, point
            frame.relativeTo, frame.relativePoint = relative, relativePoint
        end
        function late.UIDropDownMenu_GetCurrentDropDown()
            if _G.UIDROPDOWNMENU_OPEN_MENU then return _G.UIDROPDOWNMENU_OPEN_MENU end
            if _G.UIDROPDOWNMENU_INIT_MENU then return _G.UIDROPDOWNMENU_INIT_MENU end
        end
        function late.UIDropDownMenu_SetInitializeFunction(f, init) f.initialize = init end
        function late.UIDropDownMenu_SetFrameStrata(f, strata) f.listFrameStrata = strata end
        function late.UIDropDownMenu_SetDropdownButtonEnabled(b, enabled)
            if enabled then b:Enable() else b:Disable() end
        end
        function late.UIDropDownMenu_SetDisplayMode(f, mode)
            if mode ~= "MENU" then return end
            for _, key in ipairs({"Left", "Middle", "Right"}) do ddChild(f, key):Hide() end
            local b, text = ddChild(f, "Button"), ddChild(f, "Text")
            for _, key in ipairs({"NormalTexture", "DisabledTexture", "PushedTexture", "HighlightTexture"}) do
                ddChild(b, key):SetTexture(nil)
            end
            b:ClearAllPoints()
            b:SetPoint("LEFT", text, "LEFT", -9, 0)
            b:SetPoint("RIGHT", text, "RIGHT", 6, 0)
            f.displayMode = mode
        end
        -- Allocate rows across all levels when the census pool runs out.
        local function createRow(level, i)
            local name = "DropDownList"..level
            _G.CreateFrame("Button", name.."Button"..i, _G[name], "UIDropDownMenuButtonTemplate"):SetID(i)
        end
        function defs.UIDropDownMenu_CreateFrames(level, index)
            for n = _G.UIDROPDOWNMENU_MAXLEVELS + 1, level do
                local list = _G.CreateFrame("Button", "DropDownList"..n, nil, "UIDropDownListTemplate")
                list:SetFrameStrata("FULLSCREEN_DIALOG")
                list:SetToplevel(true)
                list:Hide()
                list:SetID(n)
                list:SetSize(180, 10)
                for j = 1, _G.UIDROPDOWNMENU_MAXBUTTONS do createRow(n,j) end
                _G.UIDROPDOWNMENU_MAXLEVELS = n
            end
            for i = _G.UIDROPDOWNMENU_MAXBUTTONS + 1, index do
                for n = 1, _G.UIDROPDOWNMENU_MAXLEVELS do createRow(n,i) end
                _G.UIDROPDOWNMENU_MAXBUTTONS = i
            end
        end
        function defs.UIDropDownMenu_InitializeHelper(f)
            if f ~= _G.UIDROPDOWNMENU_OPEN_MENU then _G.UIDROPDOWNMENU_MENU_LEVEL = 1 end
            _G.UIDROPDOWNMENU_INIT_MENU = f
            f.dropDownButtons = f.dropDownButtons or {}
            for level = _G.UIDROPDOWNMENU_MENU_LEVEL, _G.UIDROPDOWNMENU_MAXLEVELS do
                local name = "DropDownList"..level
                local list = _G[name]
                f.dropDownButtons[level] = nil
                list.numButtons, list.maxWidth = 0, 0
                for i = 1, _G.UIDROPDOWNMENU_MAXBUTTONS do _G[name.."Button"..i]:Hide() end
                list:Hide()
            end
            f:SetHeight(_G.UIDROPDOWNMENU_BUTTON_HEIGHT * 2)
        end
        function late.UIDropDownMenu_GetValue(i)
            local b = _G["DropDownList1Button"..i]
            return b and b.value
        end
        local function mark(b, checked, clear)
            call(ddChild(b,"Check"), "SetShown", not not checked)
            call(ddChild(b,"UnCheck"), "SetShown", not clear and not checked)
            call(b, checked and "LockHighlight" or "UnlockHighlight")
        end
        function defs.UIDropDownMenu_ClearAll(f)
            f.selectedID, f.selectedName, f.selectedValue = nil, nil, nil
            _G.UIDropDownMenu_SetText(f, "")
            local name = "DropDownList".._G.UIDROPDOWNMENU_MENU_LEVEL.."Button"
            for i = 1, _G.UIDROPDOWNMENU_MAXBUTTONS do mark(_G[name..i], false, true) end
        end
        local function ddRefresh(frame, useValue, dropdownLevel)
            local lvl = dropdownLevel or _G.UIDROPDOWNMENU_MENU_LEVEL
            local name, found = "DropDownList"..lvl, false
            local selected = _G.UIDropDownMenu_GetSelectedID(frame)
            for i = 1, _G[name].numButtons or 0 do
                local b = _G[name.."Button"..i]
                if not b.notCheckable and b:IsShown() then
                    local checked = i == selected
                    if type(b.checked) == "function" then checked = b.checked(b) end
                    mark(b, checked)
                    if checked and not b.ignoreAsMenuSelection then
                        found = true
                        defs.UIDropDownMenu_SetText(frame, useValue and b.value or b:GetText())
                    end
                end
            end
            if not found then defs.UIDropDownMenu_SetText(frame, _G.VIDEO_QUALITY_LABEL6) end
        end
        defs.UIDropDownMenu_Refresh = ddRefresh
        -- The sandbox's local AddButton bypasses the active simulated menu.
        defs.UIDropDownMenu_AddSeparator = function(level)
            local icon = { tCoordLeft = 0, tCoordRight = 1, tCoordTop = 0, tCoordBottom = 1,
                tSizeX = 0, tSizeY = 8, tFitDropDownSizeX = true }
            local row = { hasArrow = false, dist = 0, isTitle = true, isUninteractable = true,
                notCheckable = true, iconOnly = true, icon = "Interface\\Common\\UI-TooltipDivider-Transparent", iconInfo = icon }
            for key, value in pairs(icon) do row[key] = value end
            _G.UIDropDownMenu_AddButton(row, level)
        end
        env.panelDefs.UIDropDownMenu_JustifyText = function(frame, side, x, y)
            local text = frame.Text or ddChild(frame, "Text")
            text:ClearAllPoints()
            local key, offset
            if side == "LEFT" then key, offset = "Left", 27
            elseif side == "RIGHT" then key, offset = "Right", -43
            elseif side == "CENTER" then key, offset = "Middle", -5
            else return end
            text:SetPoint(side, frame[key] or ddChild(frame, key), side, not era and x or offset, not era and y or 2)
            text:SetJustifyH(side)
        end
        defs.UIDropDownMenu_CreateInfo = function() return {} end
        defs.UIDropDownMenu_Initialize = function(frame, initFunction, displayMode, level, menuList)
            frame.menuList = menuList
            _G.UIDropDownMenu_InitializeHelper(frame)
            if initFunction then
                _G.UIDropDownMenu_SetInitializeFunction(frame, initFunction)
                initFunction(frame, level, frame.menuList)
            end
            local list = _G["DropDownList"..(level or 1)]
            list.dropdown, list.shouldRefresh = frame, true
            _G.UIDropDownMenu_SetDisplayMode(frame, displayMode)
        end
        defs.UIDropDownMenu_AddButton = function(info, level)
            level = level or 1
            local menu = _G.UIDROPDOWNMENU_INIT_MENU
            if type(menu) ~= "table" then return end
            menu.dropDownButtons = menu.dropDownButtons or {}
            local list = menu.dropDownButtons[level] or {}
            menu.dropDownButtons[level] = list
            local copy = {}
            for k, v in pairs(info or {}) do copy[k] = v end
            copy.ctIndex = #list + 1
            list[#list + 1] = copy
            _G.UIDropDownMenu_CreateFrames(level, #list)
            -- Measured (gap W15, Era 1.15.9.71313 and Forever 1.60.1.71309): the game fills DropDownList<level>: numButtons and the text
            -- of DropDownList<level>Button<n>, enabled unless the info disables it.
            local listFrame, button = _G["DropDownList" .. level], _G["DropDownList" .. level .. "Button" .. #list] -- a census frame is made on demand
            if type(listFrame) == "table" then listFrame.numButtons = #list end
            if type(button) == "table" then
                button:SetID(#list)
                button:Show()
                button.value = copy.value
                if button.value == nil then button.value = copy.text end
                button.ignoreAsMenuSelection, button.notCheckable = copy.ignoreAsMenuSelection, copy.notCheckable
                button.arg1 = copy.arg1
                button.arg2 = copy.arg2
                call(button, "SetText", copy.text)
                button.checked = copy.checked
                if menu.selectedName and button:GetText() == menu.selectedName
                    or menu.selectedID and button:GetID() == menu.selectedID
                    or menu.selectedValue ~= nil and button.value == menu.selectedValue then
                    button.checked = 1
                end
                local checked = button.checked
                if type(checked) == "function" then checked = checked(button) end
                mark(button, not copy.notCheckable and checked, copy.notCheckable)
                call(button, info and (info.disabled or info.isTitle) and "Disable" or "Enable")
                call(button, "SetScript", "OnClick", function(self, mouse)
                    local value = self.checked
                    if type(value) == "function" then value = value(self) end
                    if not copy.keepShownOnClick then defs.CloseDropDownMenus(level)
                    elseif not self.notCheckable then value = not value; mark(self,value) end
                    if type(self.checked) ~= "function" then self.checked = value end
                    if type(copy.func) == "function" then copy.func(self, copy.arg1, copy.arg2, value, mouse) end
                end)
            end
        end
        defs.UIDropDownMenu_SetText = function(frame, text)
            local child = ddChild(frame, "Text")
            if child then call(child, "SetText", text) else frame.dropDownText = text end
        end
        defs.UIDropDownMenu_GetText = function(frame)
            local child = ddChild(frame, "Text")
            if child then return call(child, "GetText") end
            return frame.dropDownText
        end
        defs.UIDropDownMenu_SetWidth = function(frame, width, padding)
            call(ddChild(frame, "Middle"), "SetWidth", width)
            call(frame, "SetWidth", width + (padding or DD_PADDING * 2))
            call(ddChild(frame, "Text"), "SetWidth", padding and width or width - DD_PADDING)
            frame.noResize = 1
        end
        defs.UIDropDownMenu_SetSelectedValue = function(frame, value, useValue)
            frame.selectedName, frame.selectedID, frame.selectedValue = nil, nil, value
            ddRefresh(frame, useValue)
        end
        defs.UIDropDownMenu_SetSelectedName = function(frame, name, useValue)
            frame.selectedName, frame.selectedID, frame.selectedValue = name, nil, nil
            ddRefresh(frame, useValue)
        end
        defs.UIDropDownMenu_SetSelectedID = function(frame, id, useValue)
            frame.selectedID, frame.selectedName, frame.selectedValue = id, nil, nil
            ddRefresh(frame, useValue)
        end
        defs.UIDropDownMenu_GetSelectedValue = function(frame) return frame.selectedValue end
        defs.UIDropDownMenu_GetSelectedName = function(frame) return frame.selectedName end
        defs.UIDropDownMenu_GetSelectedID = function(frame)
            if frame.selectedID then return frame.selectedID end
            if not frame.selectedName and not frame.selectedValue then return nil end
            local name = "DropDownList".._G.UIDROPDOWNMENU_MENU_LEVEL
            local count = era and _G.UIDROPDOWNMENU_MAXBUTTONS or _G[name].numButtons
            for i = 1, count or 0 do
                local b = _G[name.."Button"..i]
                if frame.selectedName then
                    if b:GetText() == frame.selectedName then return i end
                elseif b.value == frame.selectedValue then return i end
            end
        end
        local function ddEnabled(frame, enabled)
            frame.dropDownEnabled = enabled
            call(ddChild(frame, "Button"), enabled and "Enable" or "Disable")
        end
        defs.UIDropDownMenu_EnableDropDown = function(frame) ddEnabled(frame, true) end
        defs.UIDropDownMenu_DisableDropDown = function(frame) ddEnabled(frame, false) end

        -- AuraUtil: Blizzard_FrameXMLUtil/AuraUtil.lua, read from wow-ui-source classic_era (1.15.9.71313, commit 7ad9be4573; with
        -- Classic/AuraUtil.lua) and forever (1.60.1.71309, commit e52e9b10ac; with Mainline/AuraUtil.lua). Both read C_UnitAuras (era has no
        -- UnitAura path). UnpackAuraData, FindAura, FindAuraByName, ForEachAura, ProcessAura, the compare functions and RefreshAuras;
        -- the harness installs only the names a client has (era has no GetUnitAuras, ExpirationAuraCompare, NameAuraCompare ...).
        -- An idle character has no auras, so a loop never calls back.
        -- GroupBuffMixin in Blizzard_FrameXMLUtil/AuraUtil.lua (Forever).
        if not era then
            local G = {}
            function G:OnLoad()
                self:RegisterHiddenGroupBuffsChangedEvent()
                self:RefreshHiddenGroupBuffs()
                self:RegisterGroupBuffVisualAlertsChangedEvent()
                self:RefreshGroupBuffVisualAlerts()
            end
            function G:RefreshHiddenGroupBuffs(ids)
                self.hiddenGroupBuffSpellIDs = {}
                for _, id in ipairs(ids or _G.C_UnitAuras.GetHiddenGroupBuffs()) do self.hiddenGroupBuffSpellIDs[id] = true end
            end
            function G:IsGroupBuffHidden(id)
                return id ~= nil and self.hiddenGroupBuffSpellIDs ~= nil and self.hiddenGroupBuffSpellIDs[id] == true
            end
            function G:RefreshGroupBuffVisualAlerts(rows)
                self.groupBuffVisualAlerts = {}
                for _, row in ipairs(rows or _G.C_UnitAuras.GetGroupBuffVisualAlerts()) do
                    self.groupBuffVisualAlerts[row.spellID] = row.visualValue
                end
            end
            function G:GetGroupBuffVisualAlert(id)
                if self.groupBuffVisualAlerts then return self.groupBuffVisualAlerts[id] end
            end
            for key, event in pairs({HiddenGroupBuffs = "HIDDEN_GROUP_BUFFS_CHANGED", GroupBuffVisualAlerts = "GROUP_BUFF_VISUAL_ALERTS_CHANGED"}) do
                local callback = "On" .. key .. "Changed"
                G[callback] = function(self, rows) self["Refresh" .. key](self, rows) end
                G["Register" .. key .. "ChangedEvent"] = function(self)
                    _G.EventRegistry:RegisterFrameEventAndCallback(event, self[callback], self)
                end
                G["Unregister" .. key .. "ChangedEvent"] = function(self)
                    _G.EventRegistry:UnregisterFrameEventAndCallback(event, self)
                end
            end
            defs.GroupBuffMixin = G
        end
        local dataProvider -- AuraUtil.SetDataProvider; nil is C_UnitAuras
        local function provider(name)
            local c = dataProvider or _G.C_UnitAuras
            local fn = type(c) == "table" and c[name]
            return type(fn) == "function" and fn or nil
        end
        local function unpackAura(a)
            if not a then return nil end
            return a.name, a.icon, a.applications, a.dispelName, a.duration, a.expirationTime, a.sourceUnit, a.isStealable,
                a.nameplateShowPersonal, a.spellId, a.canApplyAura, a.isBossAura, a.isFromPlayerOrPlayerPet, a.nameplateShowAll,
                a.timeMod, unpack(a.points or {})
        end
        local function auraAt(unit, index, filter)
            local get = provider("GetAuraDataByIndex")
            local a = get and get(unit, index, filter)
            return type(a) == "table" and a or nil
        end
        defs["AuraUtil.SetDataProvider"] = function(p) dataProvider = p end
        defs["AuraUtil.ClearDataProvider"] = function() dataProvider = nil end
        defs["AuraUtil.GetAuraDataByAuraInstanceID"] = function(...)
            local get = provider("GetAuraDataByAuraInstanceID")
            if get then return get(...) end
        end
        defs["AuraUtil.GetUnitAuras"] = function(...) -- forever only
            local get = provider("GetUnitAuras")
            if get then return get(...) end
        end
        defs["AuraUtil.UnpackAuraData"] = unpackAura
        defs["AuraUtil.FindAura"] = function(predicate, unit, filter, arg1, arg2, arg3)
            local index = 1
            while true do
                local packed = { unpackAura(auraAt(unit, index, filter)) }
                if packed[1] == nil then return nil end
                if predicate(arg1, arg2, arg3, unpack(packed)) then return unpack(packed) end
                index = index + 1
            end
        end
        defs["AuraUtil.FindAuraByName"] = function(auraName, unit, filter)
            local get = provider("GetAuraDataBySpellName")
            local a = get and get(unit, auraName, filter)
            return unpackAura(type(a) == "table" and a or nil)
        end
        defs["AuraUtil.ForEachAura"] = function(unit, filter, batchSize, func, usePackedAura)
            if batchSize and batchSize <= 0 then return end
            local slots, bySlot = provider("GetAuraSlots"), provider("GetAuraDataBySlot")
            if slots and bySlot then
                local token
                repeat
                    local out = { slots(unit, filter, batchSize, token) }
                    token = out[1]
                    for i = 2, #out do
                        local a = bySlot(unit, out[i])
                        if type(a) == "table" then
                            local done
                            if usePackedAura then done = func(a) else done = func(unpackAura(a)) end
                            if done then return end
                        end
                    end
                until token == nil
                return
            end
            local index = 1 -- a client with no slot API: walk the aura indexes (unmeasured, chosen, gap U10)
            while true do
                local a = auraAt(unit, index, filter)
                if not a then return end
                local done
                if usePackedAura then done = func(a) else done = func(unpackAura(a)) end
                if done then return end
                index = index + 1
            end
        end
        defs["AuraUtil.CreateFilterString"] = function(...) return table.concat({ ... }, "|") end

        -- The compare functions: a sorted aura list puts the player's own auras first. UnitIsUnit is read when called.
        local function fromPlayer(a) return (a.sourceUnit ~= nil) and _G.UnitIsUnit("player", a.sourceUnit) or false end
        local function sortExpiry(a) if a.expirationTime == nil or a.expirationTime == 0 then return math.huge end return a.expirationTime end
        local function playerFirst(a, b) -- the first three rules of DefaultAuraCompare: nil when they tie
            local af, bf = fromPlayer(a), fromPlayer(b)
            if af ~= bf then return true, af end
            if a.isPriorityAura ~= b.isPriorityAura then return true, a.isPriorityAura end
            if a.canApplyAura ~= b.canApplyAura then return true, a.canApplyAura end
        end
        local function defaultCompare(a, b)
            local decided, answer = playerFirst(a, b)
            if decided then return answer end
            return a.auraInstanceID < b.auraInstanceID
        end
        defs["AuraUtil.DefaultAuraCompare"] = defaultCompare
        defs["AuraUtil.BigDefensiveAuraCompare"] = function(a, b)
            local af, bf = fromPlayer(a), fromPlayer(b)
            if af ~= bf then return not af end -- prefers an aura the player did not cast
            if a.expirationTime ~= b.expirationTime then return a.expirationTime > b.expirationTime end
            return a.auraInstanceID < b.auraInstanceID
        end
        defs["AuraUtil.UnitFrameDebuffComparator"] = function(a, b)
            if a.debuffType ~= b.debuffType then return a.debuffType < b.debuffType end
            return defaultCompare(a, b)
        end
        -- Forever only from here to NameOnlyAuraCompare.
        defs["AuraUtil.ImportantOnlyAuraCompare"] = function(a, b)
            local isImportant = _G.C_Spell and _G.C_Spell.IsSpellImportant
            local ai = a.spellId ~= nil and isImportant(a.spellId)
            local bi = b.spellId ~= nil and isImportant(b.spellId)
            if ai ~= bi then return ai end
            return a.auraInstanceID < b.auraInstanceID
        end
        defs["AuraUtil.ExpirationAuraCompare"] = function(a, b)
            local decided, answer = playerFirst(a, b)
            if decided then return answer end
            local ae, be = sortExpiry(a), sortExpiry(b) -- permanent auras sort after timed auras
            if ae ~= be then return ae < be end
            return a.auraInstanceID < b.auraInstanceID
        end
        defs["AuraUtil.ExpirationOnlyAuraCompare"] = function(a, b)
            local ae, be = sortExpiry(a), sortExpiry(b)
            if ae ~= be then return ae < be end
            return a.auraInstanceID < b.auraInstanceID
        end
        defs["AuraUtil.NameOnlyAuraCompare"] = function(a, b)
            local an, bn = a.name or "", b.name or ""
            if an ~= bn then return an < bn end
            return a.auraInstanceID < b.auraInstanceID
        end
        defs["AuraUtil.NameAuraCompare"] = function(a, b)
            local decided, answer = playerFirst(a, b)
            if decided then return answer end
            return defs["AuraUtil.NameOnlyAuraCompare"](a, b)
        end
        defs["AuraUtil.AuraInstanceIDOnlyAuraCompare"] = function(a, b) return a.auraInstanceID < b.auraInstanceID end

        -- ProcessAura and what it asks. The game caches C_Spell answers until combat starts or ends; here each call asks again, a
        -- known difference from the source, so a test that changes an answer sees it at once. IsPriorityDebuff reads the class when called (the game reads it once at load): era adds Forbearance
        -- (25771) for a paladin and Weakened Soul (6788) for a priest, forever only Forbearance (Classic/AuraUtil.lua, Mainline/AuraUtil.lua).
        local function spellCall(name, ...)
            local c = _G.C_Spell
            local fn = type(c) == "table" and c[name]
            if type(fn) == "function" then return fn(...) end
        end
        local MINE = { player = true, pet = true, vehicle = true }
        local function visibility(spellId)
            local inCombat = _G.UnitAffectingCombat and _G.UnitAffectingCombat("player")
            local kinds = _G.Enum and _G.Enum.SpellAuraVisibilityType
            return spellCall("GetVisibilityInfo", spellId, kinds and (inCombat and kinds.RaidInCombat or kinds.RaidOutOfCombat))
        end
        defs["AuraUtil.CheckIsPriorityAura"] = function(spellId) return spellCall("IsPriorityAura", spellId) end
        defs["AuraUtil.IsPriorityDebuff"] = function(spellId)
            local class = select(2, _G.UnitClass("player"))
            if class == "PALADIN" and spellId == 25771 then return true end
            if era and class == "PRIEST" and spellId == 6788 then return true end
            return defs["AuraUtil.CheckIsPriorityAura"](spellId)
        end
        -- The client selects this function once at login. A test can switch classes without logging in.
        local source = env.st and env.st.uiSource
        if source and env.st.installedFrom["AuraUtil.IsPriorityDebuff"] == "blizzard-ui" then
            local initial, priority = select(2, _G.UnitClass("player")), _G.AuraUtil.IsPriorityDebuff
            local function currentPriority(id)
                if select(2, _G.UnitClass("player")) == initial then return priority(id) end
                return defs["AuraUtil.IsPriorityDebuff"](id)
            end
            _G.AuraUtil.IsPriorityDebuff = currentPriority
            source.env.AuraUtil.IsPriorityDebuff = currentPriority
        end
        defs["AuraUtil.ShouldDisplayDebuff"] = function(unitCaster, spellId)
            local hasCustom, alwaysShowMine, showForMySpec = visibility(spellId)
            if hasCustom then return showForMySpec or (alwaysShowMine and (MINE[unitCaster] or false)) end
            return true
        end
        defs["AuraUtil.ShouldDisplayBuff"] = function(unitCaster, spellId, canApplyAura)
            local hasCustom, alwaysShowMine, showForMySpec = visibility(spellId)
            if hasCustom then return showForMySpec or (alwaysShowMine and (MINE[unitCaster] or false)) end
            if MINE[unitCaster] and canApplyAura then return not spellCall("IsSelfBuff", spellId) end
            return false
        end
        -- IsBigDefensive reads C_UnitAuras itself, not the data provider (AuraUtil.lua; EditMode data carries isBigDefensive instead). The game
        -- caches the answer until combat changes; here each call asks again (a known difference from the source, as above). A client without the function errors, as in the game.
        defs["AuraUtil.IsBigDefensive"] = function(aura)
            if aura.isBigDefensive ~= nil then return aura.isBigDefensive end
            local call = _G.securecallfunction or function(fn, ...) return fn(...) end
            return call(_G.C_UnitAuras.AuraIsBigDefensive, aura.spellId)
        end
        -- The debuff border colors, from the DEBUFF_TYPE_*_COLOR globals when called (the game builds the table once at load).
        -- DEBUFF_DISPLAY_INFO (AuraUtil.lua, both clients): color, abbreviation, basicAtlas and dispelAtlas; forever adds dispelIconAtlas, and "None" has
        -- neither dispelAtlas nor dispelIconAtlas. GetDebuffDisplayInfoTable builds a new table each call (the game answers one table built at load).
        -- CVarCallbackRegistry:GetCVarValueBool (Blizzard_SharedXMLBase/CvarUtil.lua) is "the CVar is set and is not "0"". The census stub of the registry answers a
        -- table, which reads as true for every CVar, so the aura helpers read the CVar themselves (without the cache).
        local function cvarOn(name)
            local value = _G.GetCVar(name)
            return value ~= nil and value ~= "0"
        end
        local function debuffTable()
            local g = _G
            local info = {}
            for _, row in ipairs({ { "Magic", g.DEBUFF_TYPE_MAGIC_COLOR, g.DEBUFF_SYMBOL_MAGIC }, { "Curse", g.DEBUFF_TYPE_CURSE_COLOR, g.DEBUFF_SYMBOL_CURSE },
                { "Disease", g.DEBUFF_TYPE_DISEASE_COLOR, g.DEBUFF_SYMBOL_DISEASE }, { "Poison", g.DEBUFF_TYPE_POISON_COLOR, g.DEBUFF_SYMBOL_POISON },
                { "Bleed", g.DEBUFF_TYPE_BLEED_COLOR, g.DEBUFF_SYMBOL_BLEED } }) do
                local key = row[1]:lower()
                info[row[1]] = { color = row[2], abbreviation = row[3], basicAtlas = "ui-debuff-border-" .. key .. "-noicon", dispelAtlas = "ui-debuff-border-" .. key .. "-icon",
                    dispelIconAtlas = not era and ("RaidFrame-Icon-Debuff" .. row[1]) or nil }
            end
            info.None = { color = g.DEBUFF_TYPE_NONE_COLOR, abbreviation = "", basicAtlas = "ui-debuff-border-default-noicon" }
            return info
        end
        local function debuffInfo(dispelType)
            local info = debuffTable()
            return info[dispelType] or info.None
        end
        defs["AuraUtil.GetAuraBorderColor"] = function(dispelType) return debuffInfo(dispelType).color end -- forever only
        defs["AuraUtil.SetAuraBorderColor"] = function(borderRegion, dispelType) borderRegion:SetVertexColor(debuffInfo(dispelType).color:GetRGBA()) end
        defs["AuraUtil.SetAuraSymbol"] = function(fontstring, dispelType)
            if cvarOn("colorblindMode") then
                fontstring:SetText(debuffInfo(dispelType).abbreviation)
                fontstring:Show()
            else
                fontstring:Hide()
            end
        end
        defs["AuraUtil.GetDebuffDisplayInfoTable"] = debuffTable
        -- Era: the border is only the dispel color (Classic/AuraUtil.lua, showDispelType is not supported); forever sets an atlas (Mainline/AuraUtil.lua).
        defs["AuraUtil.SetAuraBorderAtlas"] = function(borderRegion, dispelType, showDispelType)
            if era then return _G.AuraUtil.SetAuraBorderColor(borderRegion, dispelType) end
            local info = debuffInfo(dispelType)
            borderRegion:SetAtlas(showDispelType and info.dispelAtlas or info.basicAtlas, _G.TextureKitConstants and _G.TextureKitConstants.IgnoreAtlasSize)
        end
        defs["AuraUtil.SetAuraBorderAtlasFromAura"] = function(borderRegion, auraData, showDispelType)
            if auraData.isHarmful then
                borderRegion:Show()
                _G.AuraUtil.SetAuraBorderAtlas(borderRegion, auraData.dispelName, showDispelType)
            else
                borderRegion:Hide()
            end
        end
        -- CheckSetAtlas (Blizzard_SharedXMLBase/TextureUtil.lua): the census stub answers nothing.
        defs.CheckSetAtlas = function(texture, atlasName, ...)
            if _G.C_Texture.GetAtlasInfo(atlasName) then
                texture:SetAtlas(atlasName, ...)
                return true
            end
            return false
        end
        defs["AuraUtil.GetAuraDispelTypeIcon"] = function(dispelType) return debuffInfo(dispelType).dispelIconAtlas end -- forever only
        defs["AuraUtil.SetAuraDispelTypeIcon"] = function(texture, dispelType) -- forever only
            if not _G.CheckSetAtlas(texture, _G.AuraUtil.GetAuraDispelTypeIcon(dispelType), _G.TextureKitConstants and _G.TextureKitConstants.IgnoreAtlasSize) then
                texture:SetTexture(nil)
            end
        end
        -- Forever only: a filter string is valid when each component, apart from a leading "!", is a value of AuraUtil.AuraFilters. The string is split at each
        -- "|" and space, and empty components are skipped.
        defs["AuraUtil.IsValidFilterString"] = function(filterString)
            local negation, filters = _G.AuraUtil.AuraFilterNegationPrefix, _G.AuraUtil.AuraFilters
            for component in (filterString .. "|"):gmatch("([^| ]*)[| ]") do
                local negated = component:sub(1, #negation) == negation
                if negated then component = component:sub(#negation + 1) end
                if negated and component == "" then return false, "A negation prefix ('!') must be followed by a filter component." end
                if component ~= "" then
                    local known = false
                    for _, v in pairs(filters) do if v == component then known = true end end
                    if not known then return false, ("Unknown aura filter component: '%s'"):format(component) end
                end
            end
            return true
        end
        defs["AuraUtil.IsRoleAura"] = function(aura) return aura.isTankRoleAura or aura.isHealerRoleAura or aura.isDPSRoleAura end
        defs["AuraUtil.ProcessAura"] = function(aura, displayOnlyDispellable, ignoreBuffs, ignoreDebuffs, ignoreDispelDebuffs)
            local U = _G.AuraUtil
            local changed, kind = U.AuraUpdateChangedType, U.UnitFrameDebuffType
            if aura == nil or aura.isNameplateOnly then return changed.None end
            local boss = aura.isBossAura or U.IsRoleAura(aura)
            if boss and not aura.isRaid and not ignoreDebuffs then
                aura.debuffType = aura.isHarmful and kind.BossDebuff or kind.BossBuff
                return changed.Debuff
            elseif aura.isHarmful and not aura.isRaid and not ignoreDebuffs then
                if U.IsPriorityDebuff(aura.spellId) then
                    aura.debuffType = kind.PriorityDebuff
                    return changed.Debuff
                elseif not displayOnlyDispellable and U.ShouldDisplayDebuff(aura.sourceUnit, aura.spellId) then
                    aura.debuffType = kind.NonBossDebuff
                    return changed.Debuff
                end
            elseif aura.isHelpful and not ignoreBuffs and U.ShouldDisplayBuff(aura.sourceUnit, aura.spellId, aura.canApplyAura) then
                aura.isBuff = true
                aura.isPriorityAura = U.IsPriorityDebuff(aura.spellId)
                return changed.Buff
            elseif aura.isHarmful and aura.isRaid then
                if displayOnlyDispellable and not ignoreDebuffs and not boss and U.ShouldDisplayDebuff(aura.sourceUnit, aura.spellId)
                    and not U.IsPriorityDebuff(aura.spellId) then
                    aura.debuffType = kind.NonBossRaidDebuff
                    return changed.Debuff
                elseif not ignoreDispelDebuffs and U.DispellableDebuffTypes[aura.dispelName] ~= nil then
                    aura.debuffType = boss and kind.BossDebuff or kind.NonBossRaidDebuff
                    return changed.Dispel
                end
            end
            return changed.None
        end

        -- RefreshAuras: the party and pet frames' buff and debuff buttons (Name .. suffix .. n, with Icon, Border and Cooldown children).
        -- A button the frame lacks ends a buff loop; a missing debuff button errors, as it does in the game. SHOW_CASTABLE_DEBUFFS and
        -- the two CVars are read when called.
        local function showCooldown(button, expirationTime, duration)
            local cd = _G[button .. "Cooldown"]
            if cd then _G.CooldownFrame_Set(cd, expirationTime - duration, duration, true) end
        end
        local function refreshBuffs(frame, unit, numBuffs, suffix, checkCVar)
            local frameName = frame:GetName()
            frame.hasDispellable = nil
            numBuffs = numBuffs or _G.MAX_PARTY_BUFFS
            suffix = suffix or "Buff"
            local filter = (checkCVar and cvarOn("showCastableBuffs") and _G.UnitCanAssist("player", unit)) and "HELPFUL|RAID" or "HELPFUL"
            local shown = 0
            defs["AuraUtil.ForEachAura"](unit, filter, numBuffs, function(_, icon, _, _, duration, expirationTime)
                if icon then
                    shown = shown + 1
                    local name = frameName .. suffix .. shown
                    _G[name .. "Icon"]:SetTexture(icon)
                    showCooldown(name, expirationTime, duration)
                    _G[name]:Show()
                end
                return shown >= numBuffs
            end)
            for i = shown + 1, numBuffs do
                local button = _G[frameName .. suffix .. i]
                if not button then break end
                button:Hide()
            end
        end
        local function refreshDebuffs(frame, unit, numDebuffs, suffix, checkCVar)
            local frameName = frame:GetName()
            suffix = suffix or "Debuff"
            local base = frameName .. suffix
            frame.hasDispellable = nil
            numDebuffs = numDebuffs or _G.MAX_PARTY_DEBUFFS
            local total = 0
            local unitStatus, statusColor -- the party frame's status overlay, tinted by the global debuffColor (nil unless an addon sets it)
            local isEnemy = _G.UnitCanAttack("player", unit)
            local filter = (checkCVar and cvarOn("showDispelDebuffs") and _G.UnitCanAssist("player", unit)) and "HARMFUL|RAID" or "HARMFUL"
            if unit:sub(1, 5) == "party" then unitStatus = _G[frameName .. "Status"] end
            defs["AuraUtil.ForEachAura"](unit, filter, numDebuffs, function(_, icon, _, debuffType, duration, expirationTime, caster)
                if icon and (_G.SHOW_CASTABLE_DEBUFFS == "0" or not isEnemy or caster == "player") then
                    total = total + 1
                    local name = base .. total
                    _G[name .. "Icon"]:SetTexture(icon)
                    _G.AuraUtil.SetAuraBorderColor(_G[name .. "Border"], debuffType)
                    statusColor = _G.debuffColor
                    frame.hasDispellable = 1
                    showCooldown(name, expirationTime, duration)
                    _G[name]:Show()
                end
                return total >= numDebuffs
            end)
            for i = total + 1, numDebuffs do _G[base .. i]:Hide() end
            frame.debuffTotal = total
            if frame.numDebuffs and total >= frame.numDebuffs then frame.debuffCountdown = 30 end
            if unitStatus and statusColor then unitStatus:SetVertexColor(statusColor.r, statusColor.g, statusColor.b) end
        end
        defs["AuraUtil.RefreshAuras"] = function(frame, unit, numAuras, suffix, checkCVar, showBuffs)
            if showBuffs then refreshBuffs(frame, unit, numAuras, suffix, checkCVar) else refreshDebuffs(frame, unit, numAuras, suffix, checkCVar) end
        end

        -- ItemLocation and ItemLocationMixin: Blizzard_ObjectAPI/Classic/ItemLocation.lua (era) and Mainline/ItemLocation.lua (forever), same
        -- code. IsValid asks C_Item.DoesItemExist, so an idle character's slots are not valid.
        local ILM = {}
        function ILM:Clear() self.bagID, self.slotIndex, self.equipmentSlotIndex = nil, nil, nil end
        function ILM:SetBagAndSlot(bagID, slotIndex) self:Clear(); self.bagID = bagID; self.slotIndex = slotIndex end
        function ILM:GetBagAndSlot() return self.bagID, self.slotIndex end
        function ILM:SetEquipmentSlot(equipmentSlotIndex) self:Clear(); self.equipmentSlotIndex = equipmentSlotIndex end
        function ILM:GetEquipmentSlot() return self.equipmentSlotIndex end
        function ILM:IsEquipmentSlot() return self.equipmentSlotIndex ~= nil end
        function ILM:IsBagAndSlot() return self.bagID ~= nil and self.slotIndex ~= nil end
        function ILM:HasAnyLocation() return self:IsEquipmentSlot() or self:IsBagAndSlot() end
        function ILM:IsValid()
            local c = _G.C_Item
            local exists = type(c) == "table" and c.DoesItemExist
            if type(exists) == "function" then return exists(self) end
        end
        function ILM:IsEqualToBagAndSlot(otherBagID, otherSlotIndex)
            local bagID, slotIndex = self:GetBagAndSlot()
            if bagID and slotIndex then return bagID == otherBagID and slotIndex == otherSlotIndex end
            return false
        end
        function ILM:IsEqualToEquipmentSlot(other)
            local slot = self:GetEquipmentSlot()
            if slot then return slot == other end
            return false
        end
        function ILM:IsEqualTo(other)
            if other then
                local bagID, slotIndex = self:GetBagAndSlot()
                if bagID and slotIndex then
                    local otherBag, otherSlot = other:GetBagAndSlot()
                    return bagID == otherBag and slotIndex == otherSlot
                end
                local slot = self:GetEquipmentSlot()
                if slot then return slot == other:GetEquipmentSlot() end
                return not other:HasAnyLocation()
            end
            return false
        end
        defs.ItemLocationMixin = ILM
        defs["ItemLocation.CreateEmpty"] = function() return fromMixins(ILM) end
        defs["ItemLocation.CreateFromBagAndSlot"] = function(_, bagID, slotIndex)
            local l = fromMixins(ILM); l:SetBagAndSlot(bagID, slotIndex); return l
        end
        defs["ItemLocation.CreateFromEquipmentSlot"] = function(_, slot)
            local l = fromMixins(ILM); l:SetEquipmentSlot(slot); return l
        end
        defs["ItemLocation.ApplyLocationToTooltip"] = function(_, location, tooltip)
            if location:IsEquipmentSlot() then call(tooltip, "SetInventoryItem", "player", location:GetEquipmentSlot())
            elseif location:IsBagAndSlot() then call(tooltip, "SetBagItem", location:GetBagAndSlot()) end
        end

        -- Shared/Slider/MinimalSlider.lua
        local MSM = fromMixins(CBR)
        function MSM:OnLoad()
            CBR.OnLoad(self)
            self.InteractionFlags = {}
            local cf = rawget(_G, "CreateFrame")
            if type(cf) == "function" then
                if not self.Slider then self.Slider = cf("Slider", nil, self) end
                if not self.Back then self.Back = cf("Button", nil, self) end
                if not self.Forward then self.Forward = cf("Button", nil, self) end
            end
            call(self.Back, "SetScript", "OnClick", function() self:OnStepperClicked(false) end)
            call(self.Forward, "SetScript", "OnClick", function() self:OnStepperClicked(true) end)
            for event, flag in pairs({ OnEnter = 1, OnMouseDown = 2, OnLeave = -1, OnMouseUp = -2 }) do
                call(self.Slider, "SetScript", event, function(slider)
                    if not slider:IsEnabled() then return end
                    if flag > 0 then self:SetInteractionFlag(flag) else self:ClearInteractionFlag(-flag) end
                end)
            end
            if not era and self.Slider and self.Back and self.Forward then self:InitializeNarration() end
            self:UpdateStepperStates()
        end
        function MSM:OnStepperClicked(forward)
            if not self:IsEnabled() or not self.valueStep then return end
            self:SetValue(self.value + (forward and self.valueStep or -self.valueStep))
            _G.PlaySound(_G.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end
        function MSM:SetInteractionFlag(flag)
            local first = not next(self.InteractionFlags)
            self.InteractionFlags[flag] = true
            if first then self:TriggerEvent("OnInteractStart") end
        end
        function MSM:ClearInteractionFlag(flag)
            local set = self.InteractionFlags[flag]
            self.InteractionFlags[flag] = nil
            if set and not next(self.InteractionFlags) then self:TriggerEvent("OnInteractEnd") end
        end
        function MSM:FormatValue(value)
            for index, format in pairs(self.formatters or {}) do
                local label = self.Labels and self.Labels[index]
                if label then label:SetText(format(value)); label:Show() end
            end
        end
        function MSM:Release()
            call(self.Slider, "Release")
            call(self.Slider, "SetScript", "OnValueChanged", nil) -- MinimalSlider.lua
            self.ctScript = nil
            for _, label in ipairs(self.Labels or {}) do label:Hide() end
        end
        if not era then
            function MSM:IsSliderEnabled() return self.ctEnabled ~= false end
            function MSM:GetNarrationValueText()
                for _, key in ipairs({"RightText", "TopText", "LeftText"}) do
                    local label = self[key]
                    local text = label and label:IsShown() and label:GetText()
                    if text and text ~= "" then return text end
                end
            end
            function MSM:InitializeNarration()
                call(self.Slider, "SetNarrationValueFormatter", function() return self:GetNarrationValueText() end)
                self.Back.NarrationGetName = function() return _G.NARRATION_SLIDER_DECREASE end
                self.Forward.NarrationGetName = function() return _G.NARRATION_SLIDER_INCREASE end
                self.Back.NarrationGetDescription = function() return self.Slider:NarrationGetName() end
                self.Forward.NarrationGetDescription = self.Back.NarrationGetDescription
            end
        end
        function MSM:UpdateStepperStates()
            local en = self:IsEnabled()
            call(self.Slider, en and "Enable" or "Disable")
            local canBack = en and (self.minValue == nil or self.value == nil or self.value > self.minValue)
            local canFwd = en and (self.maxValue == nil or self.value == nil or self.value < self.maxValue)
            call(self.Back, canBack and "Enable" or "Disable")
            call(self.Forward, canFwd and "Enable" or "Disable")
        end
        function MSM:Init(value, minValue, maxValue, steps, formatters)
            local before = self.value
            self.minValue, self.maxValue, self.valueStep, self.value = minValue, maxValue, (maxValue - minValue) / steps, value
            self.formatters = formatters
            call(self.Slider, "SetMinMaxValues", minValue, maxValue)
            call(self.Slider, "SetValueStep", self.valueStep)
            -- An earlier Init left its script on the slider, so a new value is reported.
            local report = self.ctScript and value ~= before
            self.ctSetting = true
            call(self.Slider, "SetValue", value)
            self.ctSetting = nil
            self:FormatValue(value)
            self:UpdateStepperStates()
            if report then self:TriggerEvent("OnValueChanged", value) end
            -- A drag moves the slider itself. SetValue below already reports its own change.
            self.ctScript = function(_, v) if not self.ctSetting then self:SetValue(v) end end
            call(self.Slider, "SetScript", "OnValueChanged", self.ctScript)
        end
        function MSM:SetValue(value)
            if self.minValue ~= nil and value < self.minValue then value = self.minValue end
            if self.maxValue ~= nil and value > self.maxValue then value = self.maxValue end
            if value == self.value then return end
            self.value, self.ctSetting = value, true
            call(self.Slider, "SetValue", value)
            self.ctSetting = nil
            self:FormatValue(value)
            self:UpdateStepperStates()
            self:TriggerEvent("OnValueChanged", value)
        end
        function MSM:GetValue() return self.value end
        function MSM:GetMinMaxValues() return self.minValue, self.maxValue end
        function MSM:SetEnabled(enabled) self.ctEnabled = enabled; self:UpdateStepperStates() end
        function MSM:IsEnabled() return self.ctEnabled ~= false end
        defs.MinimalSliderWithSteppersMixin = MSM
        defs.CreateMinimalSliderFormatter = function(labelType, value)
            if value == nil then return function(v) return v end end
            if type(value) == "function" then return value end
            return function() return value end
        end

        -- MenuVariants: Blizzard_Menu/MenuVariants.lua. The shared constants and the sound kits; the menu mixin getters ask game specific
        -- code (the file errors "Requires implementation in game specific version"), so they answer an empty mixin offline.
        defs["MenuVariants.DisabledHighlightOpacity"] = 0.4
        defs["MenuVariants.GearButtonTexture"] = [[Interface\WorldMap\GEAR_64GREY]]
        defs["MenuVariants.CancelButtonTexture"] = [[Interface\Buttons\UI-GroupLoot-Pass-Up]]
        defs["MenuVariants.GetDefaultMenuMixin"] = function() return {} end
        defs["MenuVariants.GetDefaultContextMenuMixin"] = function() return {} end

        -- DropdownButton:SetupMenu(generator): Blizzard_Menu/DropdownButton.lua. The generator runs through Menu.PopulateDescription with a
        -- root description from MenuUtil.CreateRootMenuDescription at once when the dropdown is shown, and at GenerateMenu otherwise.
        local DB = {}
        -- DropdownButton's intrinsic OnLoad initializes the registry in game.
        for key,fn in pairs(CBR) do
            if key~="OnLoad" then
                DB[key]=function(self,...)
                    if not rawget(self,"callbackTables") then
                        CBR.OnLoad(self)
                        self.Event=_G.DropdownButtonMixin.Event
                    end
                    return fn(self,...)
                end
            end
        end
        function DB:OnMenuOpened(menu)
            _G.PlaySound(_G.MenuVariants.GetDropdownOpenSoundKit())
            self:TriggerEvent(_G.DropdownButtonMixin.Event.OnMenuOpen,self)
        end
        function DB:OnMenuClosed(menu,reason)
            _G.PlaySound(_G.MenuVariants.GetDropdownCloseSoundKit())
            self:TriggerEvent(_G.DropdownButtonMixin.Event.OnMenuClose,self,menu,reason)
        end
        defs["DropdownButtonMixin.OnMenuOpened"]=DB.OnMenuOpened
        defs["DropdownButtonMixin.OnMenuClosed"]=DB.OnMenuClosed
        function DB:GenerateMenu()
            if not self.menuGenerator then return end
            local root = defs["MenuUtil.CreateRootMenuDescription"](self.menuMixin)
            populate(self.menuGenerator, self, root)
            self.menuDescription = root
            local assigned = rawget(self, "OnMenuAssigned")
            if type(assigned) == "function" then _G.securecallfunction(assigned,self) end
        end
        function DB:SetupMenu(generator)
            assert(type(generator) == "function", "DropdownButtonMixin:SetupMenu(generator): argument is not a function.")
            self.menuGenerator = generator
            if call(self, "IsShown") == true then self:GenerateMenu() end
        end
        function DB:GetMenuDescription() return self.menuDescription end
        function DB:HasElements() return self.menuDescription and #self.menuDescription.elements > 0 or false end
        function DB:ClearMenuState() self.menuDescription, self.menuGenerator = nil, nil; self:CloseMenu() end
        function DB:IsMenuOpen() return self.menu ~= nil end
        function DB:OpenMenu()
            if self:IsMenuOpen() or call(self, "IsEnabled") == false then return end
            self:GenerateMenu()
            if not self.menuDescription then return end
            self.menu = _G.Menu.GetManager():OpenMenu(self, self.menuDescription, self.menuAnchor)
            if self.menu then self:OnMenuOpened(self.menu) end
            return self.menuDescription
        end
        function DB:CloseMenu() if self.menu then self.menu:Close() end end
        function DB:UpdateSelections()
            local elems = self.menuDescription and self.menuDescription.elements or {}
            for _, el in ipairs(elems) do
                if type(el.isSelected) == "function" and el.isSelected(el.data) then
                    if el.text ~= nil then call(self, "SetText", el.text) end
                    return el
                end
            end
        end
        function DB:Pick(indexOrText)
            if not self.menuDescription then self:GenerateMenu() end
            local elems = self.menuDescription and self.menuDescription.elements or {}
            local target
            if type(indexOrText) == "number" then
                target = elems[indexOrText]
            else
                for _, el in ipairs(elems) do if el.text == indexOrText then target = el; break end end
            end
            if not target or not target:CanSelect() then return false end
            if type(target.setSelected) == "function" then
                target.setSelected(target.data)
            elseif type(target.responder) == "function" then
                target.responder(target.data)
            elseif type(target.callback) == "function" then
                target.callback(target.data)
            end
            if target.text ~= nil then call(self, "SetText", target.text) end
            self:UpdateSelections()
            self:CloseMenu()
            return true
        end
        function DB:Rotate(delta)
            if not self.menuDescription then self:GenerateMenu() end
            local elems = self.menuDescription and self.menuDescription.elements or {}
            if #elems == 0 then return false end
            local cur = 0
            for i, el in ipairs(elems) do
                if type(el.isSelected) == "function" and el.isSelected(el.data) then cur = i; break end
            end
            local nextIdx = ((cur - 1 + (delta or 1)) % #elems) + 1
            return self:Pick(nextIdx)
        end
        env.widgets9 = { dropdownbutton = DB }

        -- === Small objects (feat/l9-docobj): the duration, formatter, config and calculator objects documented in
        -- Blizzard_APIDocumentationGenerated (LuaDurationObjectAPI, NumericRuleFormatterAPI, DurationTextBindingObjectAPI, AbbreviateConfigAPI,
        -- UnitHealPredictionCalculatorAPI). Unmeasured and chosen (gap U5): the real ones are userdata the client keeps; these are tables with the
        -- documented methods and an idle answer (a zero duration, no heals). A method the documentation lacks stays missing.
        local function getTime() local g = rawget(_G, "GetTime"); return type(g) == "function" and g() or 0 end
        -- LuaDurationClockAPI and LuaDurationManualClockAPI. A manual clock
        -- advances only on explicit calls and can drive several durations.
        local Clock, times = {}, setmetatable({}, { __mode = "k" })
        Clock.__index = Clock
        function Clock:GetTime() return times[self] end
        function Clock:SetTime(time)
            if type(time) ~= "number" then error("expected a clock time", 2) end
            times[self] = time
        end
        function Clock:ResetTime() times[self] = 0 end
        function Clock:AdvanceTime(delta) times[self] = times[self] + delta end
        function Clock:RewindTime(delta) times[self] = times[self] - delta end
        defs["C_DurationUtil.CreateManualClock"] = function()
            local clock = setmetatable({}, Clock)
            clock:ResetTime()
            return clock
        end
        local DUR, durState = {}, setmetatable({}, { __mode = "k" })
        DUR.__index = DUR
        local function newDuration()
            local o = setmetatable({}, DUR)
            durState[o] = { start = 0, total = 0, mod = 1 }
            return o
        end
        if env.st then
            function env.st.bindDurationClock(o, elapsed) durState[o].elapsed = elapsed end
        end
        local function durElapsed(o)
            local s = durState[o]
            if s.total <= 0 then return 0 end
            if s.elapsed and not s.clock then return math.max(0, math.min(s.total, s.elapsed())) end
            return math.max(0, math.min(s.total, (o:GetClockTime() - s.start) * s.mod))
        end
        function DUR:SetTimeFromStart(start, duration, mod)
            durState[self] = { start = start or 0, total = duration or 0, mod = mod or 1, clock = durState[self].clock }
        end
        function DUR:SetTimeFromEnd(finish, duration, mod) self:SetTimeFromStart((finish or 0) - (duration or 0), duration, mod) end
        function DUR:SetTimeSpan(start, finish) self:SetTimeFromStart(start, math.max(0, (finish or 0) - (start or 0))) end
        function DUR:Reset() self:SetTimeFromStart(0, 0) end
        function DUR:SetToDefaults() durState[self] = { start = 0, total = 0, mod = 1 } end
        function DUR:Assign(other)
            local s = durState[other]
            if s then durState[self] = { start = s.start, total = s.total, mod = s.mod, elapsed = s.elapsed, clock = s.clock } end
        end
        function DUR:Copy() local o = newDuration(); o:Assign(self); return o end
        function DUR:GetStartTime() return durState[self].start end
        function DUR:GetEndTime() local s = durState[self]; return s.start + s.total end
        function DUR:GetTotalDuration() return durState[self].total end
        function DUR:GetModRate() return durState[self].mod end
        function DUR:GetElapsedDuration() return durElapsed(self) end
        function DUR:GetRemainingDuration() return durState[self].total - durElapsed(self) end
        function DUR:GetElapsedPercent() local t = durState[self].total; return t > 0 and durElapsed(self) / t or 0 end
        function DUR:GetRemainingPercent() local t = durState[self].total; return t > 0 and 1 - durElapsed(self) / t or 0 end
        function DUR:IsZero() return durState[self].total == 0 end
        function DUR:HasStarted() local s = durState[self]; return s.total > 0 and self:GetClockTime() >= s.start end
        function DUR:HasExpired()
            local s = durState[self]
            if s.elapsed and not s.clock then return s.total > 0 and durElapsed(self) >= s.total end
            return s.total > 0 and self:GetClockTime() >= s.start + s.total
        end
        function DUR:IsActive() return self:HasStarted() and not self:HasExpired() end
        function DUR:HasSecretValues() return false end
        function DUR:GetClockTime() return times[durState[self].clock] or getTime() end
        function DUR:GetClock() return durState[self].clock end
        function DUR:SetClock(clock)
            if clock ~= nil and times[clock] == nil then error("expected a duration clock or nil", 2) end
            durState[self].clock = clock
        end
        for _, m in ipairs({ "EvaluateElapsedDuration", "EvaluateElapsedPercent", "EvaluateRemainingDuration", "EvaluateRemainingPercent",
            "EvaluateTotalDuration" }) do DUR[m] = function() return 0 end end
        for _, m in ipairs({ "FormatElapsedDuration", "FormatRemainingDuration", "FormatTotalDuration" }) do DUR[m] = function() return "" end end
        defs["C_DurationUtil.CreateDuration"] = newDuration
        -- A spell on no cooldown has a zero duration (wiki: API C_Spell.GetSpellCooldownDuration).
        defs["C_Spell.GetSpellCooldownDuration"] = function() return newDuration() end

        -- A bag of Set*/Get* pairs: SetX stores, GetX answers the stored value or getDefault; Is/Has/Can answer false until Enable.
        local function bag(getDefault, extra)
            local v, o = {}, {}
            return setmetatable(o, { __index = function(self, key)
                if extra and extra[key] then return extra[key] end
                local kind, rest = key:match("^(%u[a-z]+)(%u.*)$")
                if kind == "Set" then return function(_, value) v[rest] = value end end
                if kind == "Get" then return function() if v[rest] == nil then return getDefault end; return v[rest] end end
                if kind == "Is" or kind == "Can" then return function() return v[rest] or false end end
                if kind == "Has" then return function() return false end end
                if key == "Enable" or key == "Disable" then return function() v.Enabled = key == "Enable" end end
                if key == "Reset" or key == "SetToDefaults" or key == "ClearTextColorCurve" then return function() v = {} end end
                if key == "UpdateFontString" then return function() end end
                if key == "Copy" then return function() return bag(getDefault, extra) end end
            end })
        end
        defs["C_DurationUtil.CreateDurationTextBinding"] = function() return bag(nil) end
        defs["CreateAbbreviateConfig"] = function(data) local o = bag(nil); o:SetAbbreviateNumberData(data); return o end
        defs["CreateUnitHealPredictionCalculator"] = function() return bag(0) end
        -- NumericRuleFormatter: the breakpoints are kept; FormatNumber writes the plain number (the real one applies the rules).
        defs["C_StringUtil.CreateNumericRuleFormatter"] = function()
            local points = {}
            local o = {}
            function o:AddBreakpoint(bp) points[#points + 1] = bp end
            function o:ClearBreakpoints() points = {} end
            function o:GetBreakpoints() return points end
            function o:SetBreakpoints(list) points = list or {} end
            function o:Copy() local c = defs["C_StringUtil.CreateNumericRuleFormatter"](); c:SetBreakpoints({ unpack(points) }); return c end
            function o:FormatNumber(n) return tostring(n) end
            return o
        end

        ------------------------------------------------------------ ButtonGroup (fix/l9-406)
        -- Blizzard_SharedXML/SelectableButton.lua and ButtonGroup.lua (forever 1.60.1 and classic_era 1.15.9, identical): CreateRadioButtonGroup,
        -- CreateButtonGroup and CreateDeselectableRadioButtonGroup, with the mixins they use. The census stubs answered nothing, so DBM-GUI's
        -- `frame.tabsGroup = CreateRadioButtonGroup()` was nil. A button joins a group by AddButton and needs the SelectableButtonMixin methods
        -- (the real templates mix them in; a plain fake button gets them from the group, as a harmless addition).
        local SB = {}
        function SB:OnLoad() self.selected = false end
        function SB:Reset() self.CanChangeSelectionOverride = nil; self.selected = false end
        function SB:OnClick() return self:SetSelected(not self:IsSelected()) end
        function SB:CanChangeSelection(newSelected)
            if self:IsSelected() == newSelected then return false end
            if self.SelectionChangeInterrupt then return self.SelectionChangeInterrupt(self, newSelected) end
            return true
        end
        function SB:SetSelectionChangeInterrupt(callback) self.SelectionChangeInterrupt = callback end
        function SB:IsSelected() return not not self.selected end
        function SB:SetSelected(newSelected)
            if self:CanChangeSelection(newSelected) then self:SetSelectedState(newSelected); self:OnSelected(newSelected) end
        end
        function SB:OnSelected() end
        function SB:SetSelectedState(newSelected) self.selected = newSelected end
        defs.SelectableButtonMixin = SB
        local function selectable(button) -- a button made without the template: the group's calls still work
            for k, v in pairs(SB) do if button[k] == nil then button[k] = v end end
        end

        local BG = fromMixins(CBR)
        BG:GenerateCallbackEvents({ "Selected", "Unselected" })
        function BG:Init() CBR.OnLoad(self); self.buttons = {} end
        function BG:SetShown(shown) for _, b in ipairs(self.buttons) do b:SetShown(shown) end end
        function BG:AddButton(button) self:AddInternal(button) end
        function BG:AddButtons(buttons) for _, b in ipairs(buttons) do self:AddInternal(b) end end
        function BG:AddInternal(button, func, group)
            selectable(button)
            self.buttons[#self.buttons + 1] = button
            local previous = button:GetScript("OnClick")
            assert(not button.previousOnClickScript)
            button.previousOnClickScript = previous
            button:SetScript("OnClick", function(_, mouseButton)
                local was = button:IsSelected()
                if previous then previous(button, mouseButton) end
                local changed = was ~= button:IsSelected()
                if not previous or changed then func(group, button, button:IsSelected()) end
            end)
        end
        function BG:RemoveButton(button) self:RemoveInternal(button) end
        function BG:RemoveButtons(buttons)
            if buttons == self.buttons then self:RemoveAllButtons() else for _, b in ipairs(buttons) do self:RemoveInternal(b) end end
        end
        function BG:RemoveInternal(button)
            defs.tDeleteItem(self.buttons, button)
            button:SetScript("OnClick", button.previousOnClickScript)
            button.previousOnClickScript = nil
        end
        function BG:SetButtons(buttons) self:RemoveAllButtons(); self:AddButtons(buttons) end
        function BG:RemoveAllButtons() for i = #self.buttons, 1, -1 do self:RemoveInternal(self.buttons[i]) end end
        function BG:GetButtons() return self.buttons end
        function BG:Reset() self:RemoveAllButtons(); self:UnregisterEvents(); self.callbacks = {} end
        function BG:FindButtonByPredicate(pred) for _, b in ipairs(self.buttons) do if pred(b) then return b end end end
        function BG:GetButtonsByPredicate(pred)
            local out = {}
            for _, b in ipairs(self.buttons) do if pred(b) then out[#out + 1] = b end end
            return out
        end
        function BG:Unselect(button) self:UnselectAtIndex(self:GetButtonIndex(button)) end
        function BG:Select(button) self:SelectAtIndex(self:GetButtonIndex(button)) end
        function BG:SelectAtIndex(index) self:SetSelectedAtIndex(index, true) end
        function BG:UnselectAtIndex(index) self:SetSelectedAtIndex(index, false) end
        function BG:SetSelectedAtIndex(index, selected)
            local button = self:GetAtIndex(index)
            if button then
                local was = button:IsSelected()
                button:SetSelected(selected)
                if was ~= button:IsSelected() then self:OnSelectionChange(button, selected) end
            end
        end
        function BG:GetSelectedButtons() return self:GetButtonsByPredicate(function(b) return b:IsSelected() end) end
        function BG:GetButtonIndex(button) return tIndexOf(self.buttons, button) end
        function BG:GetAtIndex(index) return self.buttons[index] end
        defs.ButtonGroupBaseMixin = BG

        local BGM = fromMixins(BG)
        function BGM:OnSelectionChange(button, newSelected)
            self:TriggerEvent(newSelected and BG.Event.Selected or BG.Event.Unselected, button, self:GetButtonIndex(button))
        end
        function BGM:AddInternal(button) BG.AddInternal(self, button, self.OnSelectionChange, self) end
        defs.ButtonGroupMixin = BGM
        defs.CreateButtonGroup = function() return createInit(BGM) end

        local RBG = fromMixins(BG)
        function RBG:CanChangeSelection(button, newSelected) return not (not newSelected and #self:GetSelectedButtons() == 1) end
        function RBG:OnSelectionChange(button, newSelected)
            for _, selected in ipairs(self:GetSelectedButtons()) do
                if selected ~= button then
                    selected:SetSelected(false)
                    self:TriggerEvent(BG.Event.Unselected, selected, self:GetButtonIndex(selected))
                end
            end
            self:TriggerEvent(newSelected and BG.Event.Selected or BG.Event.Unselected, button, self:GetButtonIndex(button))
        end
        function RBG:AddInternal(button)
            selectable(button)
            button:SetSelectionChangeInterrupt(function(...) return self:CanChangeSelection(...) end)
            BG.AddInternal(self, button, self.OnSelectionChange, self)
        end
        function RBG:RemoveInternal(button)
            button:SetSelectionChangeInterrupt(nil)
            BG.RemoveInternal(self, button)
        end
        defs.RadioButtonGroupMixin = RBG
        local DRBG = fromMixins(RBG)
        function DRBG:CanChangeSelection() return true end
        defs.DeselectableRadioButtonGroupMixin = DRBG
        defs.CreateRadioButtonGroup = function() return createInit(RBG) end
        defs.CreateDeselectableRadioButtonGroup = function() return createInit(DRBG) end
        ------------------------------------------------------------ Blizzard Lua ports, second batch (feat/l9-blizzlua)
        -- Ports of the Blizzard helpers addons call most that the fake client still stubbed. Nothing is drawn; a frame method a port calls
        -- is skipped when the frame lacks it. A function that opens or toggles a panel does nothing offline (no panel is modeled).
        local function G(name) return rawget(_G, name) end

        -- SharedXMLBase/FunctionUtil.lua and SharedXML/Shared/InputBox/InputBoxTemplates.lua.
        function defs.ExecuteFrameScript(frame, name, ...)
            local script = frame:GetScript(name)
            if script then xpcall(script, _G.CallErrorHandler, frame, ...) end
        end
        function defs.CallMethodOnNearestAncestor(frame, name, ...)
            local parent = frame:GetParent()
            while parent do
                if parent[name] then return true, parent[name](parent, ...) end
                parent = parent:GetParent()
            end
            return false
        end
        function defs.EditBox_SetFocus(box) box:SetFocus() end
        function defs.EditBox_HighlightText(box) box:HighlightText() end
        function defs.EditBox_ClearHighlight(box) box:HighlightText(0, 0) end
        function defs.EditBox_OnTabPressed(box)
            local nextBox = box.previousEditBox and _G.IsShiftKeyDown() and box.previousEditBox or box.nextEditBox
            if nextBox then nextBox:SetFocus() end
        end
        function defs.EditBox_HandleTabbing(box, names)
            local name, index = box:GetName()
            for i = 1, #names do if names[i] == name then index = i; break end end
            local step = _G.IsShiftKeyDown() and -1 or 1
            _G[names[(index - 1 + step) % #names + 1]]:SetFocus()
        end
        function defs.InputScrollFrame_OnEscapePressed(box) box:ClearFocus() end
        function defs.InputBoxInstructions_OnTextChanged(box) box.Instructions:SetShown(box:GetText() == "") end
        function defs.InputBoxInstructions_UpdateColorForEnabledState(box, color)
            if color then box:SetTextColor(color:GetRGBA()) end
        end
        function defs.InputBoxInstructions_OnDisable(box) defs.InputBoxInstructions_UpdateColorForEnabledState(box, box.disabledColor) end
        function defs.InputBoxInstructions_OnEnable(box) defs.InputBoxInstructions_UpdateColorForEnabledState(box, box.enabledColor) end
        if not era then
            function defs.InputBoxInstructions_ShowTooltipIfTruncated(box)
                if not box.Instructions:IsShown() or not box.Instructions:IsTruncated() then return end
                local tip = _G.GetAppropriateTooltip()
                tip:SetOwner(box, "ANCHOR_RIGHT")
                _G.GameTooltip_AddHighlightLine(tip, box.Instructions:GetText())
                tip:Show()
            end
            function defs.InputBoxInstructions_OnEnter(box)
                if box.showTooltipForTruncatedInstructions then defs.InputBoxInstructions_ShowTooltipIfTruncated(box) end
            end
            function defs.InputBoxInstructions_OnLeave(box)
                if box.showTooltipForTruncatedInstructions then _G.GetAppropriateTooltip():Hide() end
            end
        end
        function defs.SearchBoxTemplate_OnLoad(box)
            box.searchIcon:SetVertexColor(0.6, 0.6, 0.6)
            box.Instructions:SetText(box.instructionText)
        end
        function defs.SearchBoxTemplate_OnEditFocusLost(box)
            if box:GetText() == "" then
                box.searchIcon:SetVertexColor(0.6, 0.6, 0.6)
                box.clearButton:Hide()
            end
        end
        function defs.SearchBoxTemplate_OnEditFocusGained(box)
            box.searchIcon:SetVertexColor(1, 1, 1)
            box.clearButton:Show()
        end
        function defs.SearchBoxTemplate_ClearText(box) box:SetText(""); box:ClearFocus() end
        function defs.SearchBoxTemplateClearButton_OnClick(button)
            _G.PlaySound(_G.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            defs.SearchBoxTemplate_ClearText(button:GetParent())
        end
        defs.ClearButtonMixin = {
            OnEnter = function(b) b.Icon:SetAlpha(1) end,
            OnLeave = function(b) b.Icon:SetAlpha(0.5) end,
            OnMouseDown = function(b) if b:IsEnabled() then b.Icon:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -4) end end,
            OnMouseUp = function(b) b.Icon:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3) end,
            OnClick = defs.SearchBoxTemplateClearButton_OnClick,
        }
        if not era then defs.ClearButtonMixin.NarrationGetName = function() return _G.NARRATION_OBJECT_CLEAR_BUTTON end end
        defs.NumericInputBoxMixin = {
            SetOnValueChangedCallback = function(box, f) box.valueChangedCallback = f end,
            SetOnValueFinalizedCallback = function(box, f) box.valueFinalizedCallback = f end,
            OnTextChanged = function(box, user) box.valueChangedCallback(box:GetNumber(), user) end,
            OnEditFocusLost = function(box) defs.EditBox_ClearHighlight(box); box.valueFinalizedCallback(box:GetNumber()) end,
        }

        -- SharedXML/{Classic,Mainline}/SharedUIPanelTemplates.lua. The two clients use different insets.
        do
            if not era then
                function defs.FrameTemplate_SetAtticHeight(f, height)
                    local inset = f.bottomInset or f.Inset
                    if inset then inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -height) end
                end
                function defs.FrameTemplate_SetButtonBarHeight(f, height)
                    local inset = f.topInset or f.Inset
                    if inset then inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, height) end
                end
            end
            local function left(region, x)
                if not region then return end
                local anchor, target, point, _, y = region:GetPointByName("TOPLEFT")
                if anchor then region:SetPoint(anchor, target, point, x, y) end
            end
            for action, show in pairs({Show = true, Hide = false}) do
                local key = "ButtonFrameTemplate_" .. action
                defs[key .. "Attic"] = function(f)
                    local height = show and 60 or 24
                    if era then
                        local inset = f.topInset or f.Inset
                        inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -height)
                    else
                        defs.FrameTemplate_SetAtticHeight(f, height)
                    end
                    if f.TopTileStreaks then f.TopTileStreaks[action](f.TopTileStreaks) end
                end
                defs[key .. "ButtonBar"] = function(f)
                    local height = show and 26 or 4
                    if not era then return defs.FrameTemplate_SetButtonBarHeight(f, height) end
                    local name = f:GetName()
                    local inset = (show and f.topInset) or (not show and f.bottomInset) or _G[name .. "Inset"]
                    inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, height)
                    for _, suffix in ipairs({"BtnCornerLeft", "BtnCornerRight", "ButtonBottomBorder"}) do
                        local region = _G[name .. suffix]
                        region[action](region)
                    end
                end
                if era then
                    defs[key .. "Portrait"] = function(f)
                        if not show and not f.portrait then return end
                        f.portrait[action](f.portrait)
                        f.PortraitFrame[action](f.PortraitFrame)
                        if show then f.TopLeftCorner:Hide() else f.TopLeftCorner:Show() end
                        local anchor = show and f.PortraitFrame or f.TopLeftCorner
                        f.TopBorder:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 0, show and -10 or 0)
                        f.LeftBorder:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", show and 8 or 0, 0)
                    end
                else
                    local border = show and "PortraitFrameTemplate" or "ButtonFrameTemplateNoPortrait"
                    defs["ButtonFrameTemplateMinimizable_" .. action .. "Portrait"] = function(f)
                        f:SetBorder(border .. "Minimizable")
                        f:SetPortraitShown(show)
                    end
                    defs[key .. "Portrait"] = function(f)
                        f:SetBorder(border)
                        f:SetPortraitShown(show)
                        left(f.Bg, show and 2 or 7)
                        left(f.Inset, show and 4 or 9)
                        if f.TitleContainer then
                            f.TitleContainer:SetPoint("TOPLEFT", f, "TOPLEFT", show and 58 or 0, -1)
                            f.TitleContainer:SetPoint("TOPRIGHT", f, "TOPRIGHT", show and -24 or 0, -1)
                        end
                    end
                end
            end
        end

        -- Blizzard_FrameXML/SecureTemplates.lua, both clients. Read attributes only, never dispatch actions.
        do
            local suffixes = { LeftButton = "1", RightButton = "2", MiddleButton = "3" }
            for i = 4, 31 do suffixes["Button" .. i] = tostring(i) end
            defs.SecureButton_GetButtonSuffix = function(button)
                if not button or button == "" then return "" end
                return suffixes[button] or "-" .. tostring(button)
            end
            defs.SecureButton_GetEffectiveButton = function() return "LeftButton" end
            defs.SecureButton_ParseModifierString = function(msg)
                for clause in msg:gmatch("[^,]+") do
                    local key, alias = split(":", clause)
                    if _G.IsModifiedClick(key) then return alias or key:lower() end
                end
            end
            defs.SecureButton_GetModifierPrefix = function(frame)
                local list = call(frame, "GetAttribute", "modifiers")
                local alias = list and defs.SecureButton_ParseModifierString(list)
                if alias then return alias .. "-" end
                return (_G.IsAltKeyDown() and "alt-" or "") .. (_G.IsControlKeyDown() and "ctrl-" or "") ..
                    (_G.IsShiftKeyDown() and "shift-" or "")
            end
            -- The harness stores single attribute keys. Expand the three-part lookup here.
            local function attribute(frame, name, button, prefix, suffix)
                prefix = prefix or defs.SecureButton_GetModifierPrefix(frame)
                suffix = suffix or defs.SecureButton_GetButtonSuffix(button)
                local value = frame:GetAttribute(prefix .. name .. suffix)
                if value == nil then value = frame:GetAttribute("*" .. name .. suffix) end
                if value == nil then value = frame:GetAttribute(prefix .. name .. "*") end
                if value == nil then value = frame:GetAttribute("*" .. name .. "*") end
                if value == nil then value = frame:GetAttribute(name) end
                if not value and (frame:GetAttribute("useparent-" .. name) or frame:GetAttribute("useparent*")) then
                    local parent = frame.bar or frame:GetParent()
                    if parent then return attribute(parent, name, button, prefix, suffix) end
                end
                if value == "" then return nil end
                return value
            end
            defs.SecureButton_GetModifiedAttribute = attribute
            defs.SecureButton_GetAttribute = function(frame, name) return attribute(frame, name, nil, "", "") end
            local function unitFor(frame, button, prefix)
                local unit = attribute(frame, "unit", button, prefix)
                if not unit then return end
                local tail = attribute(frame, "unitsuffix", button, prefix)
                if tail then
                    unit = (unit .. tail):gsub("^([^%d]+)(%d+)[pP][eE][tT]", "%1pet%2")
                    if not prefix then unit = unit:gsub("^[pP][lL][aA][yY][eE][rR][pP][eE][tT]", "pet") end
                end
                return unit
            end
            defs.SecureButton_GetUnit = function(frame) return unitFor(frame, nil, "") end
            defs.SecureButton_GetModifiedUnit = function(frame, button)
                local function get(name) return attribute(frame, name, button) end
                local unit = unitFor(frame, button)
                if unit then
                    if get("toggleForVehicle") then
                        local owner, pet = unit:gsub("[pP][eE][tT](%d)", "%1")
                        if pet == 0 then owner, pet = unit:gsub("^[pP][eE][tT]", "player") end
                        local base, targets = owner:gsub("[tT][aA][rR][gG][eE][tT]", "")
                        local key = base:lower()
                        if not (key:match("^mouseover") or key:match("^focus") or key:match("^arena%d")) and _G.UnitHasVehicleUI(base) then
                            if pet > 0 then return owner end
                            if targets == 0 or get("allowVehicleTarget") then
                                unit = unit:gsub("^[pP][lL][aA][yY][eE][rR]", "pet"):gsub("^(%a+)(%d+)", "%1pet%2")
                            end
                        end
                    end
                    return unit
                end
                if get("checkmouseovercast") and _G.GetCVarBool("enableMouseoverCast") and
                    (_G.GetModifiedClick("MOUSEOVERCAST") == "NONE" or _G.IsModifiedClick("MOUSEOVERCAST")) and _G.UnitExists("mouseover") then
                    local action = frame:CalculateAction(button)
                    local friendly = _G.UnitIsFriend("player", "mouseover")
                    local matches = friendly and _G.C_ActionBar.IsHelpfulAction or _G.C_ActionBar.IsHarmfulAction
                    if matches(action, true) then return "mouseover" end
                end
                if get("checkselfcast") and _G.IsModifiedClick("SELFCAST") then return "player" end
                if get("checkfocuscast") and _G.IsModifiedClick("FOCUSCAST") then return "focus" end
            end
        end

        -- Blizzard_ActionBar/Shared/ActionButton.lua, both clients. Older fixtures omit isActive.
        do
            local function apply(timer, info, suppressed, charge)
                local duration = info and (charge and info.cooldownDuration or info.duration)
                if suppressed or not info or info.isActive == false or (info.isActive == nil and (duration or 0) <= 0) then
                    call(timer, "Clear")
                elseif charge then
                    call(timer, "SetCooldown", info.cooldownStartTime, duration, info.chargeModRate)
                else
                    call(timer, "SetCooldown", info.startTime, duration, info.modRate)
                end
            end
            defs.ActionButton_ApplyCooldown = function(normal, cd, charges, ch, control, loc)
                local replace = loc and loc.shouldReplaceNormalCooldown
                apply(control, loc)
                apply(charges, ch, replace, true)
                apply(normal, cd, replace)
            end
            defs.ActionButton_UpdateCooldown = function(self)
                local cd, ch, loc
                if self.spellID then
                    cd = _G.C_Spell.GetSpellCooldown(self.spellID)
                    ch = _G.C_Spell.GetSpellCharges(self.spellID)
                    if self.enableLOCCooldown then loc = _G.C_Spell.GetSpellLossOfControlCooldownInfo(self.spellID) end
                else
                    cd = _G.C_ActionBar.GetActionCooldown(self.action)
                    ch = _G.C_ActionBar.GetActionCharges(self.action)
                    if self.enableLOCCooldown then loc = _G.C_ActionBar.GetActionLossOfControlCooldownInfo(self.action) end
                end
                defs.ActionButton_ApplyCooldown(self.cooldown, cd, self.chargeCooldown, ch, self.lossOfControlCooldown, loc)
            end
            defs.ActionButton_UpdateCooldownNumberHidden = function(self)
                local value = _G.GetCVar("countdownForCooldowns")
                call(self.cooldown, "SetHideCountdownNumbers", value == nil or value == "0")
            end
        end

        -- Cooldown.lua (Blizzard_FrameXMLUtil/Cooldown.lua, era and forever): CooldownFrame_Set / CooldownFrame_Clear.
        defs.CooldownFrame_Clear = function(self) call(self, "Clear") end
        defs.CooldownFrame_Set = function(self, start, duration, enable, forceShowDrawEdge, modRate)
            if enable and enable ~= 0 and start > 0 and duration > 0 then
                call(self, "SetDrawEdge", not not forceShowDrawEdge)
                call(self, "SetCooldown", start, duration, modRate)
            else
                defs.CooldownFrame_Clear(self)
            end
        end
        -- SetDesaturation: Blizzard_UIParent/Shared/UIParent.lua (era). SetItemButtonTextureVertexColor: Blizzard_ItemButton/*/ItemButtonTemplate.lua.
        defs.SetDesaturation = function(texture, desaturation) call(texture, "SetDesaturated", desaturation) end
        -- Blizzard_ItemButton/{Shared,Classic,Mainline}/ItemButtonTemplate.lua.
        do
            local B = {}
            defs.ItemButtonMixin = B
            local function named(b, suffix)
                local name = call(b, "GetName")
                if name then return _G[name .. suffix] end
            end
            local function icon(b) return b.Icon or b.icon or named(b, "IconTexture") end
            defs.GetItemButtonIconTexture, B.GetItemButtonIconTexture = icon, icon
            function B:SetBagID(id) self.bagID = id end
            function B:GetBagID() return self.bagID end
            function B:GetSlotAndBagID() return self:GetID(), self:GetBagID() end
            function B:GetItem() return self.item end
            function B:SetItemSource(loc) self.itemLocation = loc end
            function B:UpdateCraftedProfessionsQualityShown()
                local t = self.ProfessionQualityOverlay
                if t then
                    local show = not self.isCraftedItem or call(_G.ProfessionsFrame, "IsShown") or self.alwaysShowProfessionsQuality
                    t:SetShown(self.isProfessionItem and show)
                end
            end
            function B:GetItemLocation() return self.itemLocation end
            function B:GetItemLink() return self.itemLink end
            function B:GetItemID()
                local link = self:GetItemLink()
                if link then return (_G.C_Item.GetItemInfoInstant(link)) end
            end
            function B:GetItemInfo()
                local loc = self:GetItemLocation()
                local items = _G.C_Item
                if loc then return items.GetItemLink(loc), items.GetItemQuality(loc), items.GetItemIcon(loc) end
                local item = self:GetItem()
                if item then
                    local _, link, quality, _, _, _, _, _, _, texture = items.GetItemInfo(item)
                    return link, quality, texture
                end
            end
            function B:SetItemButtonAnchorPoint(point, x, y)
                self.Count:ClearAllPoints()
                self.Count:SetPoint(point, x, y)
            end
            function B:SetItemButtonScale(scale) self.Count:SetScale(scale) end
            function B:SetAlpha(alpha)
                for _, key in ipairs({"icon", "IconBorder", "IconOverlay", "Stock", "Count"}) do self[key]:SetAlpha(alpha) end
            end
            function defs.GetFormattedItemQuantity(n, max) return n > (max or 9999) and "*" or n end
            function defs.SetItemButtonCount(b, n, abbreviate)
                if not b then return end
                n = n or 0
                b.count = n
                local text = b.Count or named(b, "Count")
                if n > (era and 1 or b.minDisplayCount or 1) or (b.isBag and n > 0) then
                    text:SetText(abbreviate and _G.AbbreviateNumbers(n) or defs.GetFormattedItemQuantity(n, b.maxDisplayCount))
                    text:SetTextColor(_G.HIGHLIGHT_FONT_COLOR:GetRGB())
                    text:Show()
                else
                    text:Hide()
                end
            end
            function B:SetItemButtonCount(n) _G.SetItemButtonCount(self, n) end
            function B:GetItemButtonCount() return self.count end
            defs.GetItemButtonCount = B.GetItemButtonCount
            function defs.SetItemButtonStock(b, n)
                if not b then return end
                b.numInStock = n or ""
                local stock = named(b, "Stock") or b.Stock
                if b.numInStock > 0 then
                    stock:SetFormattedText(_G.MERCHANT_STOCK, n)
                    stock:Show()
                else
                    stock:Hide()
                end
            end
            function defs.SetItemButtonReagentCount(b, need, owned)
                local have = _G.AbbreviateNumbers(owned)
                b.Count:SetFormattedText(_G.TRADESKILL_REAGENT_COUNT, have, need)
                if floor(b.Count:GetStringWidth()) > floor(b.Icon:GetWidth() + 0.5) then
                    b.Count:SetFormattedText("%s\n/%s", have, need)
                end
            end
            function defs.SetItemButtonDesaturated(b, value)
                if b then call(icon(b), "SetDesaturated", value) end
            end
            function defs.SetItemButtonNameFrameVertexColor(b, ...)
                if b then (b.NameFrame or named(b, "NameFrame")):SetVertexColor(...) end
            end
            function defs.SetItemButtonNormalTextureVertexColor(b, ...)
                if b then (era and named(b, "NormalTexture") or b:GetNormalTexture()):SetVertexColor(...) end
            end
            function defs.SetItemButtonSlotVertexColor(b, ...)
                if b then (era and named(b, "SlotTexture") or b.SlotTexture):SetVertexColor(...) end
            end
            function defs.SetItemButtonSubTexture(b, asset)
                if b then
                    local t = b.subicon or named(b, "SubIconTexture")
                    t:SetShown(not not asset)
                    t:SetTexture(asset)
                end
            end
            local function baseTexture(b, asset)
                local t = icon(b)
                if not t then return end
                if era then
                    t:SetShown(not not asset)
                    t:SetTexture(asset)
                    return
                end
                local atlas
                if not asset then asset, atlas = _G.GetItemButtonBackgroundTexture(b) end
                t:SetShown(asset ~= nil)
                if atlas then t:SetAtlas(asset, false, nil, true)
                else t:SetTexture(asset); t:SetTexCoord(0, 1, 0, 1) end
            end
            local function tint(b, r, g, blue) call(icon(b), "SetVertexColor", r, g, blue) end
            local function dispatch(method, base)
                return function(b, ...)
                    if not b then return end
                    if not era and type(b[method]) == "function" then return b[method](b, ...) end
                    return base(b, ...)
                end
            end
            defs.SetItemButtonTexture = dispatch("SetItemButtonTexture", baseTexture)
            defs.SetItemButtonTextureVertexColor = dispatch("SetItemButtonTextureVertexColor", tint)
            local function defaultColor(q) return _G.BAG_ITEM_QUALITY_COLORS[q] end
            defs["ColorManager.GetColorDataForBagItemQuality"] = function(q)
                if not era then
                    local key = _G.ITEM_QUALITY_OVERRIDES[q]
                    local info = key and _G.C_ColorOverrides.GetColorOverrideInfo(key)
                    if info then return info.overrideColor end
                end
                return defaultColor(q)
            end
            local white = [[Interface\Common\WhiteIconFrame]]
            if era then
                function defs.SetItemButtonQuality(b)
                    b.IconBorder:SetTexture(white)
                    b.IconOverlay:Hide()
                    b.IconBorder:Hide()
                end
            else
                B.SetItemButtonTexture, B.SetItemButtonTextureVertexColor = baseTexture, tint
                function B:GetItemButtonBackgroundTexture()
                    if self.emptyBackgroundTexture then return self.emptyBackgroundTexture end
                    if self.emptyBackgroundAtlas then return self.emptyBackgroundAtlas, true end
                end
                defs.GetItemButtonBackgroundTexture = dispatch("GetItemButtonBackgroundTexture", B.GetItemButtonBackgroundTexture)
                defs["ColorManager.GetDefaultColorDataForBagItemQuality"] = defaultColor
                function defs.SetItemButtonBorder_Base(b, asset, atlas)
                    b.IconBorder:SetShown(asset ~= nil)
                    if asset then
                        if atlas then b.IconBorder:SetAtlas(asset) else b.IconBorder:SetTexture(asset) end
                    end
                end
                defs.SetItemButtonBorder = dispatch("SetItemButtonBorder", defs.SetItemButtonBorder_Base)
                function B:SetItemButtonBorderVertexColor(r, g, blue) call(self.IconBorder, "SetVertexColor", r, g, blue) end
                defs.SetItemButtonBorderVertexColor = dispatch("SetItemButtonBorderVertexColor", B.SetItemButtonBorderVertexColor)
                local function clear(t)
                    if not t then return end
                    t:SetVertexColor(1, 1, 1)
                    t:SetAtlas(nil)
                    t:SetTexture(nil)
                    t:Hide()
                end
                function defs.ClearItemCraftingQualityOverlay(b) clear(b.ProfessionQualityOverlay) end
                function defs.ClearItemButtonOverlay(b)
                    clear(b.IconOverlay)
                    clear(b.IconOverlay2)
                    clear(b.ProfessionQualityOverlay)
                    b.isProfessionItem, b.isCraftedItem = false, false
                end
                local function professionOverlay(b, info)
                    if not info then return end
                    if not b.ProfessionQualityOverlay then
                        local t = b:CreateTexture(nil, "OVERLAY")
                        t:SetPoint("TOPLEFT", -3, 2)
                        t:SetDrawLayer("OVERLAY", 7)
                        b.ProfessionQualityOverlay = t
                    end
                    b.ProfessionQualityOverlay:SetAtlas(info.iconInventory, true)
                    B.UpdateCraftedProfessionsQualityShown(b)
                    _G.EventRegistry:RegisterCallback("ItemButton.UpdateCraftedProfessionQualityShown", B.UpdateCraftedProfessionsQualityShown, b)
                end
                function defs.SetItemCraftingQualityOverlayOverride(b, info)
                    b.professionQualityOverlayOverride = info
                    professionOverlay(b, info)
                end
                function defs.SetItemCraftingQualityOverlay(b, item)
                    if b.noProfessionQualityOverlay then return end
                    local info
                    if item then
                        info = _G.C_TradeSkillUI.GetItemReagentQualityInfo(item)
                        if info then b.isCraftedItem = false
                        else
                            info = _G.C_TradeSkillUI.GetItemCraftedQualityInfo(item)
                            b.isCraftedItem = info ~= nil
                        end
                    end
                    b.isProfessionItem = info ~= nil
                    professionOverlay(b, b.professionQualityOverlayOverride or info)
                end
                function defs.SetItemButtonOverlay(b, item, q)
                    _G.ClearItemButtonOverlay(b)
                    local items, t = _G.C_Item, b.IconOverlay
                    local atlas, color
                    if _G.C_AzeriteEmpoweredItem.IsAzeriteEmpoweredItemByID(item) then atlas = "AzeriteIconFrame"
                    elseif items.IsCorruptedItem(item) then atlas = "Nzoth-inventory-icon"
                    elseif items.IsCosmeticItem(item) then atlas = "CosmeticIconFrame"
                    elseif _G.C_Soulbinds.IsItemConduitByItemInfo(item) then
                        atlas = "ConduitIconFrame"
                        if b.IconOverlay2 then
                            b.IconOverlay2:SetAtlas("ConduitIconFrame-Corners")
                            b.IconOverlay2:Show()
                        end
                    elseif items.IsCurioItem(item) or items.IsRelicItem(item) then atlas = "delves-curios-icon-border"
                    elseif items.IsDecorItem(item) then atlas, color = "housing-item-wood-frame_64", _G.HIGHLIGHT_FONT_COLOR
                    else return _G.SetItemCraftingQualityOverlay(b, item) end
                    if atlas == "ConduitIconFrame" or atlas == "delves-curios-icon-border" then
                        local get = _G.ColorManager.GetColorDataForBagItemQuality
                        color = get(q) or get(_G.Enum.ItemQuality.Common)
                    end
                    if color then t:SetVertexColor(color.r, color.g, color.b) end
                    t:SetAtlas(atlas)
                    t:Show()
                end
                function B:SetItemButtonQuality(q, item, suppress, bound, ignore)
                    _G.ClearItemButtonOverlay(self)
                    local colors = _G.ColorManager
                    local c = (ignore and colors.GetDefaultColorDataForBagItemQuality or colors.GetColorDataForBagItemQuality)(q)
                    if item and not suppress then _G.SetItemButtonOverlay(self, item, q, bound) end
                    if c then
                        local relic = item and _G.C_ItemSocketInfo.IsArtifactRelicItem(item)
                        _G.SetItemButtonBorder(self, relic and [[Interface\Artifacts\RelicIconFrame]] or white)
                        _G.SetItemButtonBorderVertexColor(self, c.r, c.g, c.b)
                    else
                        _G.SetItemButtonBorder(self)
                    end
                end
                defs.SetItemButtonQuality = dispatch("SetItemButtonQuality", B.SetItemButtonQuality)
            end
        end
        defs.EditBox_ClearFocus = function(self) call(self, "ClearFocus") end
        -- SearchBoxTemplate_OnTextChanged: Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.lua (the clear button and the icon tint).
        defs.SearchBoxTemplate_OnTextChanged = function(self)
            if type(self) ~= "table" then return end
            local empty = call(self, "HasFocus") ~= true and call(self, "GetText") == ""
            call(self.searchIcon, "SetVertexColor", empty and 0.6 or 1, empty and 0.6 or 1, empty and 0.6 or 1)
            call(self.clearButton, empty and "Hide" or "Show")
            if self.Instructions then defs.InputBoxInstructions_OnTextChanged(self) end
        end
        -- SetRaidTargetIconTexture: Blizzard_UnitFrame/Classic/TargetFrame.lua (the 4 x 4 sheet of 64 pixel icons in a 256 pixel texture).
        defs.SetRaidTargetIconTexture = function(texture, index)
            index = index - 1
            local left, top = (index % 4) * 0.25, math.floor(index / 4) * 0.25
            call(texture, "SetTexCoord", left, left + 0.25, top, top + 0.25)
        end
        -- SetClampedTextureRotation: Blizzard_SharedXMLBase/TextureUtil.lua. Only the rotation check and the stored angle (no geometry offline).
        defs.SetClampedTextureRotation = function(texture, degrees)
            if degrees ~= 0 and degrees ~= 90 and degrees ~= 180 and degrees ~= 270 then
                error("SetRotation: rotationDegrees must be 0, 90, 180, or 270")
            end
            if type(texture) == "table" then texture.rotationDegrees = degrees end
        end

        -- Difficulty colors: Blizzard_UIParent/Vanilla/UIParent.lua (era: green range, -2) and Blizzard_FrameXMLUtil/Mainline/DifficultyUtil.lua
        -- (forever: trivial range, -4). The color tables are the census's QuestDifficultyColors (Blizzard_FrameXMLBase/Constants.lua).
        local function diffColor(key)
            local c, h = G("QuestDifficultyColors"), G("QuestDifficultyHighlightColors")
            return c and c[key], h and h[key]
        end
        local function playerLevel() local f = G("UnitLevel"); return f and f("player") or 0 end
        defs.GetRelativeDifficultyColor = function(unitLevel, challengeLevel)
            local diff = challengeLevel - unitLevel
            if diff >= 5 then return diffColor("impossible")
            elseif diff >= 3 then return diffColor("verydifficult")
            elseif diff >= (era and -2 or -4) then return diffColor("difficult") end
            local range = era and G("GetQuestGreenRange") and G("GetQuestGreenRange")() or (G("UnitQuestTrivialLevelRange") and G("UnitQuestTrivialLevelRange")("player"))
            if -diff <= (range or 0) then return diffColor("standard") end
            return diffColor("trivial")
        end
        defs.GetCreatureDifficultyColor = function(level) return defs.GetRelativeDifficultyColor(playerLevel(), level) end
        -- Blizzard_FrameXMLUtil/{Classic,Mainline}/QuestUtils.lua.
        defs.QuestUtils_GetQuestName = function(id)
            local title = _G.C_TaskQuest.GetQuestInfoByQuestID(id)
            if title then return title end
            if not era then return _G.C_QuestLog.GetTitleForQuestID(id) or "" end
            local row = _G.GetQuestLogIndexByID(id)
            if row and row > 0 then return _G.GetQuestLogTitle(row) or "" end
            return _G.C_QuestLog.GetQuestInfo(id) or ""
        end
        if era then
            defs.QuestUtils_IsQuestWorldQuest = function(id)
                local _, _, kind = _G.GetQuestTagInfo(id)
                return kind ~= nil
            end
            -- Blizzard_UIPanels_Game/Vanilla/QuestLogFrame.lua uses visible row numbers, including headers.
            defs.QuestLog_GetFirstSelectableQuest = function()
                local count = _G.GetNumQuestLogEntries()
                for row = 1, count do
                    local title, _, _, header = _G.GetQuestLogTitle(row)
                    if title and not header then return row end
                end
                return count
            end
            defs.QuestLog_SetSelection = function(row)
                if row == 0 then call(G("QuestLogDetailScrollFrame"), "Hide"); return end
                _G.SelectQuestLogEntry(row)
                local _, _, _, header, collapsed = _G.GetQuestLogTitle(row)
                if header then
                    if collapsed then _G.ExpandQuestHeader(row) else _G.CollapseQuestHeader(row) end
                    return
                end
                local frame = G("QuestLogFrame")
                if frame then frame.selectedButtonID = row end
                _G.QuestLog_UpdateQuestDetails()
            end
            defs.QuestLog_SetFirstValidSelection = function()
                _G.QuestLog_SetSelection(_G.QuestLog_GetFirstSelectableQuest())
            end
            defs.QuestWatch_Update = function()
                local frame, lines, width = G("QuestWatchFrame"), 0, 0
                local function line(text)
                    lines = lines + 1
                    local label = G("QuestWatchLine" .. lines)
                    call(label, "SetText", text)
                    call(label, "Show")
                    width = math.max(width, call(label, "GetWidth") or 0)
                end
                local watches = _G.GetNumQuestWatches()
                for i = 1, watches do
                    local row = _G.GetQuestIndexForWatch(i)
                    local count = row and _G.GetNumQuestLeaderBoards(row) or 0
                    if count > 0 then
                        line(_G.GetQuestLogTitle(row))
                        for j = 1, count do line(" - " .. (_G.GetQuestLogLeaderBoard(j, row) or "")) end
                    end
                end
                call(G("QuestLogTrackTracking"), "SetVertexColor", watches > 0 and 0 or 1, watches > 0 and 1 or 0, 0)
                if lines == 0 then call(frame, "Hide"); return end
                call(frame, "Show")
                call(frame, "SetHeight", (lines + 1) * 13)
                call(frame, "SetWidth", width + 10)
                for i = lines + 1, G("MAX_QUESTWATCH_LINES") or 0 do call(G("QuestWatchLine" .. i), "Hide") end
            end
        else
            defs.QuestUtils_IsQuestWorldQuest = function(id) return _G.C_QuestLog.IsWorldQuest(id) end
            defs.QuestUtils_IsQuestWatched = function(id) return id and _G.C_QuestLog.GetQuestWatchType(id) ~= nil end
            defs.QuestUtils_IsQuestBonusObjective = function(id)
                return _G.C_QuestLog.IsQuestTask(id) and not _G.QuestUtils_IsQuestWorldQuest(id)
            end
            -- Blizzard_UIPanels_Game/Mainline/QuestMapFrame.lua. Closing details keeps the selected quest.
            local detailID
            local function details()
                local frame = G("QuestMapFrame")
                return frame and frame.DetailsFrame
            end
            defs.QuestMapFrame_GetDetailQuestID = function()
                local pane = details()
                if pane then return pane.questID end
                return detailID
            end
            defs.QuestMapFrame_GetFocusedQuestID = defs.QuestMapFrame_GetDetailQuestID
            defs.QuestMapFrame_ShowQuestDetails = function(id)
                _G.C_QuestLog.SetSelectedQuest(id)
                detailID = id
                local pane = details()
                if pane then pane.questID = id; call(pane, "Show") end
                call(G("WorldMapFrame"), "SetFocusedQuestID", id)
            end
            defs.QuestMapFrame_OpenToQuestDetails = function(id)
                _G.OpenQuestLog()
                _G.QuestMapFrame_ShowQuestDetails(id)
            end
            defs.QuestMapFrame_CloseQuestDetails = function()
                detailID = nil
                local pane = details()
                if pane then
                    call(pane, "Hide")
                    pane.questID, pane.returnMapID, pane.questMapID = nil, nil, nil
                end
                call(G("WorldMapFrame"), "ClearFocusedQuestID")
            end
        end
        -- QuestUtils.lua checks fixed rewards before choices. Equal quality keeps the earlier item.
        defs.QuestUtils_GetQuestLogRewardInfo = function(index, id, kind)
            if kind == "choice" then return _G.GetQuestLogChoiceInfo(index, id) end
            return _G.GetQuestLogRewardInfo(index, id)
        end
        defs.QuestUtils_GetBestQualityItemRewardIndex = function(id)
            local index, kind, best = nil, nil, -1
            local function scan(rewardType, count, info)
                for i = 1, count do
                    local _, _, _, quality = info(i, id)
                    if quality > best then index, kind, best = i, rewardType, quality end
                end
            end
            scan("reward", _G.GetNumQuestLogRewards(id), _G.GetQuestLogRewardInfo)
            scan("choice", _G.GetNumQuestLogChoices(id), _G.GetQuestLogChoiceInfo)
            return index, kind
        end
        defs.GetQuestDifficultyColor = function(level) return defs.GetRelativeDifficultyColor(playerLevel(), level) end

        -- Blizzard_SharedXMLBase/Color.lua and Blizzard_SharedXML/ColorUtil.lua.
        defs.WrapTextInColorCode = function(text, colorHexString) return ("|c%s%s|r"):format(colorHexString, text) end
        defs["C_ColorUtil.WrapTextInColorCode"] = defs.WrapTextInColorCode
        defs["C_ColorUtil.WrapTextInColor"] = function(text, color)
            return defs.WrapTextInColorCode(text, env.generateTextColorCode(color))
        end
        -- ColorUtilDocumentation.lua specifies hue -1 for achromatic RGB. Use degrees for the six sectors.
        defs["C_ColorUtil.ConvertRGBToHSV"] = function(r, g, b)
            local v = math.max(r, g, b)
            local d = v - math.min(r, g, b)
            if d == 0 then return -1, 0, v end
            local h
            if v == r then h = (g - b) / d
            elseif v == g then h = 2 + (b - r) / d
            else h = 4 + (r - g) / d end
            return (h % 6) * 60, d / v, v
        end
        defs["C_ColorUtil.ConvertHSVToRGB"] = function(h, s, v)
            if s == 0 then return v, v, v end
            local sector = (h % 360) / 60
            local low = v * (1 - s)
            local mid = low + v * s * (1 - math.abs(sector % 2 - 1))
            if sector < 1 then return v, mid, low end
            if sector < 2 then return mid, v, low end
            if sector < 3 then return low, v, mid end
            if sector < 4 then return low, mid, v end
            if sector < 5 then return mid, low, v end
            return v, low, mid
        end
        defs["C_ColorUtil.ConvertHSVToHSL"] = function(h, s, v)
            local l = v * (1 - s / 2)
            if l == 0 or l == 1 then return h, 0, l end
            return h, (v - l) / math.min(l, 1 - l), l
        end
        defs["C_ColorUtil.ConvertHSLToHSV"] = function(h, s, l)
            local v = l + s * math.min(l, 1 - l)
            return h, v == 0 and 0 or 2 * (1 - l / v), v
        end
        defs.CreateColorFromHexString = function(hexColor)
            if #hexColor == 8 then
                local function byte(i) return tonumber(hexColor:sub(i, i + 1), 16) / 255 end
                return _G.CreateColor(byte(3), byte(5), byte(7), byte(1))
            end
            soft("CreateColorFromHexString input must be hexadecimal digits in this format: AARRGGBB.")
        end
        -- Blizzard_SharedXMLBase: ErrorUtil (CallErrorHandler), MathUtil (Wrap, FrameDeltaLerp), TableUtil (MergeTable), FunctionUtil (RunNextFrame).
        defs.CallErrorHandler = function(...) local h = _G.geterrorhandler and _G.geterrorhandler(); if h then return h(...) end end
        defs.Wrap = function(value, max) return (value - 1) % max + 1 end
        defs.FrameDeltaLerp = function(a, b, amount)
            local tick = G("GetTickTime") and G("GetTickTime")() or 0
            return a + (b - a) * math.min(math.max(amount * tick * 60, 0), 1)
        end
        defs.MergeTable = function(destination, source) for k, v in pairs(source) do destination[k] = v end end
        defs.RunNextFrame = function(callback) return _G.C_Timer.After(0, callback) end
        -- FrameUtil.lua and InputUtil.lua. Classic SharedUIPanelTemplates always uses the root.
        do
            local alternate
            defs.GetAppropriateTopLevelParent = function(excluded)
                if not era and alternate and alternate ~= excluded and alternate:IsShown() then return alternate end
                return G("UIParent") or G("GlueParent")
            end
            defs.SetAlternateTopLevelParent = function(parent)
                alternate = parent
                _G.EventRegistry:TriggerEvent("UI.AlternateTopLevelParentChanged", parent)
            end
            defs.ClearAlternateTopLevelParent = function()
                alternate = nil
                _G.EventRegistry:TriggerEvent("UI.AlternateTopLevelParentChanged")
            end
            defs["InputUtil.GetCursorPosition"] = function(parent)
                local x, y = _G.GetCursorPosition()
                local scale = parent:GetEffectiveScale()
                return x / scale, y / scale
            end
            defs["InputUtil.AnchorRegionToCursor"] = function(region, point)
                local parent = _G.GetAppropriateTopLevelParent()
                local x, y = _G.InputUtil.GetCursorPosition(parent)
                local _, _, _, inset = parent:GetPointByName("TOPLEFT")
                region:ClearAllPoints()
                region:SetPoint(point, parent, "BOTTOMLEFT", x - (inset or 0), y)
            end
            if not era then
                defs["InputUtil.GetAnchorPositionAtCursor"] = function()
                    local x, y = _G.InputUtil.GetCursorPosition(_G.GetAppropriateTopLevelParent())
                    return x, y - _G.GetScreenHeight()
                end
            end
        end
        -- GetAppropriateTooltip (FrameUtil.lua): GameTooltip with a UIParent. SecondsToTimeAbbrev (Blizzard_SharedXML/TimeUtil.lua, deprecated).
        defs.GetAppropriateTooltip = function() return G("GameTooltip") end
        defs.SecondsToTimeAbbrev = function(seconds, thresholdOverride)
            local threshold = thresholdOverride or 1.5
            local units = { { 86400, "DAY_ONELETTER_ABBR", "%d d" }, { 3600, "HOUR_ONELETTER_ABBR", "%d h" }, { 60, "MINUTE_ONELETTER_ABBR", "%d m" } }
            for _, u in ipairs(units) do
                if seconds >= u[1] * threshold then return G(u[2]) or u[3], math.ceil(seconds / u[1]) end
            end
            return G("SECOND_ONELETTER_ABBR") or "%d s", seconds
        end
        -- Blizzard_MoneyFrame/{Shared,Classic,Mainline}/MoneyFrame.lua. Tooltip money frames reuse one type record per client.
        do
            local function fixed(frame) return frame.staticMoney end
            local types = {
                STATIC = { UpdateFunc = fixed, collapse = 1 },
                TOOLTIP = { UpdateFunc = fixed, collapse = 1, showSmallerCoins = "Backpack" },
                AUCTION = { UpdateFunc = fixed, collapse = 1, showSmallerCoins = "Backpack", fixedWidth = 1 },
                AUCTION_TOOLTIP = { UpdateFunc = fixed, collapse = 1, showSmallerCoins = "Backpack", fixedWidth = 1, align = 1 },
                QUEST_REWARDS = { UpdateFunc = fixed, collapse = 1, checkGoldThreshold = 1 },
                BLACKMARKET = { UpdateFunc = fixed, collapse = 1, fixedWidth = 1 },
                GUILD_REPAIR = { UpdateFunc = fixed, collapse = 1, showSmallerCoins = "Backpack" },
                REFORGE = { UpdateFunc = fixed, collapse = 1, showSmallerCoins = "Backpack" },
                PLAYER = { collapse = 1, canPickup = 1, showSmallerCoins = "Backpack",
                    UpdateFunc = function(frame) return _G.MoneyFrame_UpdateTrialErrorButton(frame) end,
                    OnloadFunc = function(frame) frame:RegisterEvent("TRIAL_STATUS_UPDATE") end,
                    PickupFunc = function(_, amount) _G.PickupPlayerMoney(amount) end,
                    DropFunc = function() _G.DropCursorMoney() end },
            }
            if env.st then env.st.moneyTypes=types end
            defs.AddMoneyTypeInfo = function(kind, info) if not types[kind] then types[kind] = info end end
            defs.GetMoneyTypeInfoField = function(kind, field) return types[kind][field] end
            defs.MoneyFrame_SetType = function(frame, kind)
                local info = types[kind]
                if not info then
                    _G.SetBasicMessageDialogText("Invalid money type: " .. (kind or (era and "INVALID TYPE" or kind)))
                    return
                end
                frame.info, frame.moneyType = info, kind
                for _, name in ipairs({ "GoldButton", "SilverButton", "CopperButton" }) do
                    call(frame[name], "EnableMouse", not not info.canPickup)
                end
            end
            -- Blizzard_GameTooltip/Classic/GameTooltip.lua replaces the shared cleanup and resets alignment.
            if era then
                defs.MoneyFrame_ResetAlignment = function(frame)
                    if type(frame) ~= "table" then frame = _G[frame] end
                    frame.alignPrefixWidth, frame.alignGoldWidth, frame.alignSilverWidth = nil, nil, nil
                    frame.alignCopperWidth, frame.alignMoneyWidth = nil, nil
                end
                -- Blizzard_SharedXML/Classic/GameTooltipTemplate.lua
                defs["GameTooltipMixin.OnTooltipCleared"] = function(tip)
                    _G.GameTooltip_ClearMoney(tip)
                    _G.GameTooltip_ClearInsertedFrames(tip)
                end
            end
            -- Model stored amounts and the default coin display. No font metrics or pixel clipping.
            defs.MoneyFrame_Update = function(frame, money, forceShow)
                if type(frame) ~= "table" then frame = _G[frame] end
                if not frame then return end
                money = money or 0
                if not era then
                    forceShow = forceShow or frame.forceShow
                    frame.lastArgMoney, frame.lastArgForceShow = money, forceShow
                end
                frame.staticMoney, frame.showTooltip = money, nil
                local gold, silver, copper = math.floor(money / 10000), math.floor(money / 100) % 100, money % 100
                local info = frame.info or {}
                local function coin(button, text, shown)
                    call(button, "SetText", tostring(text))
                    call(button, "SetShown", not info.collapse or not not shown)
                end
                coin(frame.GoldButton, _G.BreakUpLargeNumbers(gold), gold > 0)
                coin(frame.SilverButton, silver, silver > 0 or gold > 0 and info.showSmallerCoins)
                coin(frame.CopperButton, copper, copper > 0 or info.showSmallerCoins or forceShow)
            end
            defs.SetTooltipMoney = function(tip, money, kind, prefix, suffix)
                _G.GameTooltip_AddBlankLinesToTooltip(tip, 1)
                tip.numMoneyFrames = tip.numMoneyFrames or 0
                local index = (tip.shownMoneyFrames or 0) + 1
                local name = tip:GetName() .. "MoneyFrame" .. index
                local frame = _G[name]
                if not frame then
                    frame = _G.CreateFrame("Frame", name, tip, "TooltipMoneyFrameTemplate")
                    tip.numMoneyFrames = tip.numMoneyFrames + 1
                    _G.MoneyFrame_SetType(frame, "STATIC")
                end
                call(frame.PrefixText or _G[name .. "PrefixText"], "SetText", prefix)
                call(frame.SuffixText or _G[name .. "SuffixText"], "SetText", suffix)
                if kind then _G.MoneyFrame_SetType(frame, kind) end
                local line = tip:NumLines()
                frame:SetPoint("LEFT", call(tip, "GetLeftLine", line) or _G[tip:GetName() .. "TextLeft" .. line], "LEFT", prefix and 4 or 0, 0)
                frame:Show()
                tip.shownMoneyFrames = index
                _G.MoneyFrame_Update(name, money)
                if (call(tip, "GetMinimumWidth") or 0) < frame:GetWidth() then call(tip, "SetMinimumWidth", frame:GetWidth()) end
                tip.hasMoney = 1
            end
            defs.GameTooltip_ClearMoney = function(tip)
                if not tip.shownMoneyFrames then return end
                for i = 1, tip.shownMoneyFrames do
                    local frame = _G[tip:GetName() .. "MoneyFrame" .. i]
                    if frame then
                        frame:Hide()
                        _G.MoneyFrame_SetType(frame, "STATIC")
                        if era then _G.MoneyFrame_ResetAlignment(frame) end
                    end
                end
                tip.shownMoneyFrames = nil
            end
        end
        -- GetClassAtlas (Blizzard_SharedXML/SharedConstants.lua) and GetMoneyString (FormattingUtil.lua; the texture strings are Constants.lua's).
        defs.GetClassAtlas = function(className) return ("classicon-%s"):format(className) end
        defs.GetMoneyString = function(money, separateThousands, _, showZeroAsGold, color)
            local gold, silver, copper = math.floor(money / 10000), math.floor(money % 10000 / 100), money % 100
            local function tex(name, fallback, n) return (G(name) or fallback):format(n, 0, 0) end
            local goldString = tex("GOLD_AMOUNT_TEXTURE", [[%d|TInterface\MoneyFrame\UI-GoldIcon:%d:%d:2:0|t]], separateThousands and defs.FormatLargeNumber and defs.FormatLargeNumber(gold) or gold)
            local silverString = tex("SILVER_AMOUNT_TEXTURE", [[%d|TInterface\MoneyFrame\UI-SilverIcon:%d:%d:2:0|t]], silver)
            local copperString = tex("COPPER_AMOUNT_TEXTURE", [[%d|TInterface\MoneyFrame\UI-CopperIcon:%d:%d:2:0|t]], copper)
            local parts = {}
            if showZeroAsGold and money == 0 then parts[1] = goldString
            else
                if gold > 0 then parts[#parts + 1] = goldString end
                if silver > 0 then parts[#parts + 1] = silverString end
                if copper > 0 or #parts == 0 then parts[#parts + 1] = copperString end
            end
            local text = table.concat(parts, " ")
            return color and call(color, "WrapTextInColorCode", text) or text
        end
        -- ToggleDropDownMenu / CloseDropDownMenus: Blizzard_SharedXML/*/UIDropDownMenu.lua. UIDROPDOWNMENU_OPEN_MENU names the open menu; opening
        -- initializes it (the buttons land in frame.dropDownButtons); the same menu again closes it. Nothing is drawn.
        defs.CloseDropDownMenus = function(level)
            for i = level or 1, _G.UIDROPDOWNMENU_MAXLEVELS do _G["DropDownList"..i]:Hide() end
            if (level or 1) <= 1 then _G.UIDROPDOWNMENU_OPEN_MENU = nil end
        end
        defs.ToggleDropDownMenu = function(level, value, dropDownFrame, anchorName, xOffset, yOffset, menuList, button)
            level = level or 1
            dropDownFrame = dropDownFrame or _G.UIDROPDOWNMENU_OPEN_MENU or _G.UIDROPDOWNMENU_INIT_MENU
            if type(dropDownFrame) ~= "table" then return false end
            _G.UIDROPDOWNMENU_MENU_LEVEL, _G.UIDROPDOWNMENU_MENU_VALUE = level, value
            _G.UIDropDownMenu_CreateFrames(level, 0)
            local listFrame = _G["DropDownList" .. level]
            if listFrame:IsShown() and _G.UIDROPDOWNMENU_OPEN_MENU == dropDownFrame then
                defs.CloseDropDownMenus(level)
                return false
            end
            if level == 1 then _G.UIDROPDOWNMENU_OPEN_MENU = dropDownFrame end
            local scale = _G.UIParent:GetScale()
            if _G.GetCVar("useUIScale") == "1" then scale = math.min(scale, tonumber(_G.GetCVar("uiscale")) or scale) end
            listFrame:SetScale(scale)
            listFrame:ClearAllPoints()
            if level > 1 and button then
                local parent = button:GetParent()
                local anchor = (parent:GetName() or ""):match("^DropDownList%d$") and button or parent
                listFrame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 0, 0)
            elseif anchorName == "cursor" then
                local x, y = _G.GetCursorPosition()
                listFrame:SetPoint("TOPLEFT", nil, "BOTTOMLEFT", x/scale + (xOffset or 0), y/scale + (yOffset or 0))
            else
                local name = dropDownFrame:GetName()
                local relative = dropDownFrame.relativeTo or anchorName or dropDownFrame.Left or name and _G[name.."Left"]
                xOffset, yOffset = dropDownFrame.xOffset or xOffset, dropDownFrame.yOffset or yOffset
                if not xOffset or not yOffset then xOffset, yOffset = 8, 22 end
                listFrame:SetPoint(dropDownFrame.point or "TOPLEFT", relative, dropDownFrame.relativePoint or "BOTTOMLEFT", xOffset, yOffset)
            end
            _G.UIDropDownMenu_Initialize(dropDownFrame, dropDownFrame.initialize, nil, level, menuList)
            if listFrame.numButtons == 0 then return false end
            -- Measured (gap W15): the list shows on FULLSCREEN_DIALOG with one anchor, 16 high for each button and 15 above and below.
            listFrame:SetFrameStrata(dropDownFrame.listFrameStrata or "FULLSCREEN_DIALOG")
            listFrame:SetHeight(listFrame.numButtons * 16 + 30)
            listFrame:Show()
            return true
        end
        -- CloseMenus (Blizzard_UIParentPanelManager): closes the drop-down menus and the special windows.
        defs.CloseMenus = function() defs.CloseDropDownMenus(); defs.CloseSpecialWindows() end
        -- Blizzard_GameTooltip/Classic and Mainline/GameTooltip.lua. The two clients reset different state on hide.
        defs.GameTooltip_ClearStatusBars = function(tip)
            if tip.statusBarPool then tip.statusBarPool:ReleaseAll() end
        end
        defs.GameTooltip_ClearProgressBars = function(tip)
            if tip.progressBarPool then tip.progressBarPool:ReleaseAll() end
        end
        defs.GameTooltip_ClearWidgetSet = function(tip)
            if era then
                if tip.widgetSetID then
                    UIWidgetManager:UnregisterWidgetSetContainer(tip.widgetSetID, tip.widgetContainer)
                    tip.widgetSetID = nil
                end
            elseif tip.widgetContainer then
                tip.widgetContainer:UnregisterForWidgetSet()
            end
        end
        defs.GameTooltip_ClearStatusBarWatch = function(tip)
            if tip.StatusBar then tip.StatusBar:ClearWatch() end
        end
        defs["GameTooltipUnitHealthBarMixin.UpdateUnitHealth"] = function(bar)
            local guid = bar:GetAttribute("guid")
            local percent = guid and UnitPercentHealthFromGUID(guid)
            if percent then bar:SetValue(percent) end
        end
        defs["GameTooltipUnitHealthBarMixin.StopUpdates"] = function(bar)
            bar:UpdateUnitHealth()
            bar:SetAttribute("guid", nil)
        end
        defs["GameTooltipUnitHealthBarMixin.ClearWatch"] = function(bar)
            bar:StopUpdates()
            bar:Hide()
        end
        defs.GameTooltip_HideBattlePetTooltip = function()
            if BattlePetTooltip then BattlePetTooltip:Hide() end
        end
        defs["TooltipComparisonManager.Clear"] = function(self, tip)
            if not self.tooltip or (tip and self.tooltip ~= tip) then return end
            self.comparisonItem, self.comparisonIndex, self.compareInfo, self.anchorFrame = nil, nil, nil, nil
            for _, frame in ipairs(self.tooltip.shoppingTooltips or {}) do frame:Hide() end
            self.tooltip = nil
        end
        defs["NarratableTooltipMixin.OnShow"] = function(tip) EventRegistry:TriggerEvent("Tooltip.OnShown", tip) end
        local function narration(tip, title)
            local parts = {}
            for _, region in ipairs({tip:GetRegions()}) do
                if region:IsObjectType("FontString") then
                    local text = region:GetText()
                    if text and text ~= "" then
                        if title then return text end
                        parts[#parts+1] = text
                    end
                end
            end
            if #parts > 1 then return table.concat(parts, NARRATION_SEPARATOR, 2) end
            return nil
        end
        defs["NarratableTooltipMixin.NarrationGetName"] = function(tip) return narration(tip,true) end
        defs["NarratableTooltipMixin.NarrationGetDescription"] = function(tip) return narration(tip,false) end
        defs["NarratableTooltipMixin.OnHide"] = function(tip) EventRegistry:TriggerEvent("Tooltip.OnHidden", tip) end
        defs["GameTooltipMixin.OnHide"] = function(tip) GameTooltip_OnHide(tip) end
        defs["TooltipDataHandlerMixin.ClearHandlerInfo"] = function(tip) tip.infoList, tip.processingInfo = nil, nil end
        defs["GameTooltipDataMixin.ClearHandlerInfo"] = defs["TooltipDataHandlerMixin.ClearHandlerInfo"]
        defs.GameTooltip_OnHide = function(tip)
            if era then
                tip.needsReset = true
            else
                NarratableTooltipMixin.OnHide(tip)
                for _, info in ipairs(tip.infoList or {}) do
                    local kind = info.tooltipData.worldLootObjectInventoryType
                    if kind then EventRegistry:TriggerEvent("WorldLootObjectTooltip.Hidden", kind, tip) end
                end
                tip.waitingForData = false
            end
            if tip.NineSlice then SharedTooltip_SetBackdropStyle(tip, nil, tip.IsEmbedded) end
            if era then tip.default, tip.overrideComparisonAnchorFrame, tip.overrideComparisonAnchorSide = nil, nil, nil end
            GameTooltip_ClearMoney(tip)
            GameTooltip_ClearStatusBars(tip)
            GameTooltip_ClearProgressBars(tip)
            GameTooltip_ClearWidgetSet(tip)
            if era then
                for _, frame in pairs(tip.shoppingTooltips or {}) do frame:Hide() end
                tip.comparing = false
            else
                TooltipComparisonManager:Clear(tip)
                GameTooltip_HideBattlePetTooltip()
                if tip.ItemTooltip then EmbeddedItemTooltip_Hide(tip.ItemTooltip) end
                tip:ClearPadding()
                tip:ClearHandlerInfo()
                GameTooltip_ClearStatusBars(tip)
                GameTooltip_ClearStatusBarWatch(tip)
                tip.suppressAutomaticCompareItem = false
            end
        end

        -- Blizzard_GameTooltip/Classic/GameTooltip.lua uses fixed spacing. SharedTooltipTemplates.lua adds padding and rounding.
        defs.GameTooltip_InsertFrame = function(tip, frame, padding)
            local height, needed = tip:GetLeftLine(2):GetLineHeight(), frame:GetHeight()
            local spacing, offset = 2, 0
            if tip.GetCustomLineSpacing then
                spacing, offset = tip:GetCustomLineSpacing() or 2, padding or 0
                height, needed = _G.Round(height), _G.Round(needed + offset)
            end
            if height + spacing <= 0 then error("Invalid tooltip line spacing", 2) end
            local n, first = ceil(needed / (height + spacing)), tip:NumLines() + 1
            _G.GameTooltip_AddBlankLinesToTooltip(tip, n)
            frame:SetParent(tip)
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", tip:GetLeftLine(first), "TOPLEFT", 0, 0 - offset)
            tip.insertedFrames = tip.insertedFrames or {}
            local width = frame:GetWidth()
            if tip:GetMinimumWidth() < width then tip:SetMinimumWidth(width) end
            frame:Show()
            table.insert(tip.insertedFrames, frame)
            return n * height + (n - 1) * spacing
        end
        local function clearInserted(tip, detach)
            for _, frame in ipairs(tip.insertedFrames or {}) do
                if detach then frame:SetParent(nil) end
                frame:Hide()
            end
            tip.insertedFrames = nil
        end
        defs.SharedTooltip_ClearInsertedFrames = function(tip) clearInserted(tip, false) end
        defs.GameTooltip_ClearInsertedFrames = function(tip) clearInserted(tip, true) end
        defs.GameTooltip_SetDefaultAnchor = function(tooltip, parent) -- Blizzard_SharedXML/SharedTooltipTemplates.lua (era: GameTooltip.lua)
            call(tooltip, "SetOwner", parent, "ANCHOR_NONE")
            if type(tooltip) == "table" then tooltip.default = 1 end
        end
        defs.HandleModifiedItemClick = function() return false end -- no modifier is held, so no modified click handles the link

        -- Deprecated action bar functions (Blizzard_DeprecatedActionBar, forever; C functions in era). An idle character has no action.
        for _, name in ipairs({ "HasAction", "IsAttackAction", "IsCurrentAction", "IsAutoRepeatAction", "IsConsumableAction", "IsEquippedAction" }) do
            defs[name] = function() return false end
        end
        defs.IsUsableAction = function() return false, false end
        defs.IsActionInRange = function() return nil end -- nil: the action has no range requirement
        defs.GetActionTexture = function() return nil end
        defs.GetActionText = function() return nil end
        defs.GetActionCount = function() return 0 end
        defs.GetBonusBarOffset = function() return 0 end
        defs.IsEncounterInProgress = function() return false end -- Blizzard_DeprecatedInstanceEncounter; no boss fight is running
        if not era then -- Blizzard_Deprecated/Shared/Deprecated_12_1_0.lua: false for each of the three weapon slots, the rest nil
            defs.GetWeaponEnchantInfo = function() return false, nil, nil, nil, false, nil, nil, nil, false, nil, nil, nil end
        end
        -- Classic UIParent and Forever InputUtil. Only the tooltip owner may
        -- change the cursor on a periodic update.
        defs.ShowInspectCursor = function() _G.SetCursor("INSPECT_CURSOR") end
        defs.CursorUpdate = function(region)
            if region.hasItem and _G.IsModifiedClick("DRESSUP") then (era and _G or _G.InputUtil).ShowInspectCursor()
            else _G.ResetCursor() end
        end
        defs.CursorOnUpdate = function(region)
            if _G.GameTooltip:IsOwned(region) then (era and _G or _G.InputUtil).CursorUpdate(region) end
        end
        if not era then
            defs["InputUtil.ShowInspectCursor"] = defs.ShowInspectCursor
            defs["InputUtil.CursorUpdate"] = defs.CursorUpdate
            defs["InputUtil.CursorOnUpdate"] = defs.CursorOnUpdate
            defs.ShowInspectCursor = function() _G.InputUtil.ShowInspectCursor() end
            defs.CursorUpdate = function(region) _G.InputUtil.CursorUpdate(region) end
            defs.CursorOnUpdate = function(region) _G.InputUtil.CursorOnUpdate(region) end
        end
        -- Deprecated_ChatInfo retains the nil-emote cancellation path.
        defs.CancelEmote = function() _G.C_ChatInfo.CancelEmote() end
        defs.DoEmote = function(token, target, suppress)
            if token ~= nil then return _G.C_ChatInfo.PerformEmote(token, target, suppress) end
            _G.C_ChatInfo.CancelEmote()
            return false
        end
        defs["Settings.GetColorblindSettingsLabel"] = function()
            return era and _G.COLORBLIND_LABEL or _G.COLORS_LABEL
        end
        -- InputBoxTemplates and SharedUIPanelTemplates defer scrolling until
        -- the viewport has a range. Move in half pages without an unbounded loop.
        defs.ScrollingEdit_SetCursorOffsets = function(edit, offset, height)
            edit.cursorOffset, edit.cursorHeight = offset, height
        end
        defs.ScrollingEdit_OnCursorChanged = function(edit, _, y, _, h)
            _G.ScrollingEdit_SetCursorOffsets(edit, y, h)
            edit.handleCursorChange = true
        end
        defs.ScrollingEdit_OnUpdate = function(edit, _, frame)
            if not edit.handleCursorChange then return end
            frame = frame or edit:GetParent()
            local h, limit = frame:GetHeight(), frame:GetVerticalScrollRange()
            if h < 1 or limit < 1 then return end
            local start, step, y = frame:GetVerticalScroll(), h / 2, -edit.cursorOffset
            local scroll = start
            if y < scroll then scroll = math.max(0, scroll - step * math.ceil((scroll - y) / step)) end
            local overflow = y + edit.cursorHeight - scroll - h
            if overflow > 0 then scroll = math.min(limit, scroll + step * math.ceil(overflow / step)) end
            if scroll ~= start then frame:SetVerticalScroll(scroll) end
            edit.handleCursorChange = false
        end
        -- Hook targets and panel openers: they open or click a panel that is not modeled. Each answers what the source returns without one.
        for _, name in ipairs({
            "QuestRewardItem_OnClick", "PaperDollItemSlotButton_OnClick", "MerchantItemButton_OnClick",
            "ContainerFrameItemButton_OnClick", "QuestLogTitleButton_OnClick", "QuestLogRewardItem_OnClick", "BankFrameItemButtonGeneric_OnClick",
            "MerchantFrame_UpdateMerchantInfo",
            "ActionButtonDown", "SecureHandlerSetFrameRef", "RegisterUnitWatch", "UnregisterUnitWatch",
            "BNSendGameData",
        }) do defs[name] = noop end
        defs.GetLFGMode = function() return nil end -- not queued

        -- Prefer late UI source unless it depends on missing XML frame setup.
        local lateDefs = env.panelDefs
        -- SharedXMLBase/TextureUtil.lua and CvarUtil.lua.
        function lateDefs.GetTexCoordsByGrid(x, y, width, height, cellWidth, cellHeight)
            local dx, dy = cellWidth / width, cellHeight / height
            return (x - 1) * dx, x * dx, (y - 1) * dy, y * dy
        end
        function lateDefs.GetCVarNumberOrDefault(name)
            return tonumber(_G.GetCVar(name)) or tonumber(_G.GetCVarDefault(name))
        end
        -- SharedXML/HybridScrollFrame.lua and Classic/SharedUIPanelTemplates.lua or Shared/InputBox/InputBoxTemplates.lua.
        function lateDefs.HybridScrollFrame_GetOffset(frame)
            local offset = frame.offset or 0
            return math.floor(offset), offset
        end
        function lateDefs.ScrollingEdit_OnLoad(edit)
            _G.ScrollingEdit_SetCursorOffsets(edit, 0, 0)
        end
        function lateDefs.ScrollingEdit_OnTextChanged(edit, scrollFrame)
            edit.handleCursorChange = true
            _G.ScrollingEdit_OnUpdate(edit, 0, scrollFrame)
        end
        -- SharedXML/TimeUtil.lua excludes whole days from the clock.
        function lateDefs.SecondsToClock(seconds, zeroHours)
            local units = _G.ConvertSecondsToUnits(seconds)
            if units.hours > 0 or zeroHours then
                return _G.format(_G.HOURS_MINUTES_SECONDS, units.hours, units.minutes, units.seconds)
            end
            return _G.format(_G.MINUTES_SECONDS, units.minutes, units.seconds)
        end
        -- Era Blizzard_UIParent/Shared/UIParent.lua.
        if era then
            function lateDefs.BuildColoredListString(...)
                local result
                for i = 1, select("#", ...), 2 do
                    local label, normal = select(i, ...)
                    if not normal then label = _G.RED_FONT_COLOR_CODE .. label .. _G.FONT_COLOR_CODE_CLOSE end
                    if i == 1 then result = label else result = result .. ", " .. label end
                end
                return result
            end
        end
        -- Era UIParent.lua and Forever TimeUtil.lua.
        lateDefs[era and "BetterDate" or "TimeUtil.BetterDate"] = function(pattern, timestamp)
            local suffix = _G.date("*t", timestamp).hour >= 12 and _G.TIMEMANAGER_PM or _G.TIMEMANAGER_AM
            pattern = pattern:gsub("^%%p", suffix):gsub("([^%%])%%p", "%1" .. suffix)
            return _G.date(pattern, timestamp)
        end
        do
            lateDefs[era and "RecentTimeDate" or "TimeUtil.GetRecentTimeDate"] = function(year, month, day, hour)
                if year and year ~= 0 then return _G.format(_G.LASTONLINE_YEARS, year) end
                if month and month ~= 0 then return _G.format(_G.LASTONLINE_MONTHS, month) end
                if day and day ~= 0 then return _G.format(_G.LASTONLINE_DAYS, day) end
                if hour and hour ~= 0 then return _G.format(_G.LASTONLINE_HOURS, hour) end
                return _G.LASTONLINE_MINS
            end
        end
        continuableContainer(defs, era)
        utilityHelpers(lateDefs, era)
        settingsHelpers(defs, lateDefs, env, era)
        dumpHelpers(lateDefs)
        bagPanels(era and lateDefs or defs, era)
        characterPanels(lateDefs, env, era)
        questWindows(lateDefs, defs, env, era)
        questPanels(lateDefs, env, era)
        defs.ToggleFriendsFrame, lateDefs.ToggleFriendsFrame = lateDefs.ToggleFriendsFrame, nil
        if era then
            defs.ToggleCharacter, lateDefs.ToggleCharacter = lateDefs.ToggleCharacter, nil
            defs.QuestLog_UpdateQuestDetails, lateDefs.QuestLog_UpdateQuestDetails = lateDefs.QuestLog_UpdateQuestDetails, nil
        end
        lateDefs.SetBasicMessageDialogText = function(text, force)
            local dialog = _G.BasicMessageDialog
            if force or not dialog:IsShown() then
                dialog.Text:SetText(text)
                dialog:Show()
            end
        end
        lateDefs["GossipFrameSharedMixin.SelectGossipOption"] = function(frame, index)
            local row = frame.gossipOptions and frame.gossipOptions[index]
            if row then _G.C_GossipInfo.SelectOptionByIndex(row.orderIndex) end
        end
        lateDefs.SelectGossipOption = function(index)
            local frame = _G.GossipFrame
            if frame and frame:IsShown() then frame:SelectGossipOption(index) end
        end
        textureHelpers(lateDefs, era)
        layoutHelpers(lateDefs, era)
        chatFrameMethods(lateDefs, env, era)
        mapPins(lateDefs, env, era)
        compareTooltips(lateDefs, env, era)
        counterBars(defs, era)
        unitDisplay(lateDefs, env, era)
        if not era then unitHelpers(lateDefs) end
        -- Era's UI source loader silences registrations on its private driver.
        movementFader(era and defs or lateDefs)
        rulesHelpers(lateDefs, env, era)
        if not era then
            playerSpells(lateDefs)
            assistedCombat(defs, lateDefs, env)
            resourceDisplay(lateDefs, env, defs)
        end
        raidNotices(lateDefs, env, era)
        if not era then inputTransitions(lateDefs) end
        worldMaps(lateDefs, era)
        spellAlerts(lateDefs)
        menuControls(lateDefs, env, era)
        frameUtilities(lateDefs, env, era)
        helpWidgets(lateDefs, env, era, defs.CreateFramePool)
        presetLayouts(lateDefs, env, era)
        if not era then bagSettings(lateDefs, defs, env) end
        itemReferences(lateDefs, env, era)
        chatWindowSetters(lateDefs, era)
        local initFrames = env.after9
        env.after9 = function()
            -- Blizzard stores the label in frame.name. GetName must keep the original widget name.
            for i = 1, 10 do
                local name = "ChatFrame" .. i
                local f = rawget(_G, name)
                if f then f.GetName = function() return name end end
            end
            for path, fn in pairs(lateDefs) do
                if fn == mapExtensionPoint then
                    env.st.clientHooks = env.st.clientHooks or {}
                    env.st.clientHooks[path] = true
                end
                local t = _G
                for ns in path:gmatch("([^.]+)%.") do
                    t = rawget(t, ns)
                    if type(t) ~= "table" then t = nil; break end
                end
                local key = path:match("([^.]+)$")
                if t and env.st.generated[path] and t[key] == env.st.generated[path] then
                    rawset(t, key, fn)
                    env.st.installedFrom[path] = "fake_blizzard.lua"
                end
            end
            local gossip = _G.GossipFrame
            if gossip and _G.GossipFrameSharedMixin and not rawget(gossip, "SelectGossipOption") then
                gossip.SelectGossipOption = _G.GossipFrameSharedMixin.SelectGossipOption
            end
            initFrames()
        end
        -- The names this block sets: a census answer for one of them (nothing, as the stub gave) does not replace it (H.level8).
        env.level9Names = {}
        for path in pairs(lateDefs) do env.level9Names[path] = true end
        for k, v in pairs(defs) do
            if before9[k] ~= v then env.level9Names[k] = true end
            if v == noop and env.nothingNames then
                local function target(...) env.onDefault(k, ...) end
                defs[k], env.nothingNames[k] = target, target
            end
        end
    end

    return defs
end
