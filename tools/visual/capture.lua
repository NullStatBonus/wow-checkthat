-- Private level 9 observer. No addon getters, frame methods or timers are invoked by the traversal.
local root, json, job, name, review, scenario = ...
local open, rename, stdin = io.open, os.rename, io.stdin
local stockTabParts,stockTab
local templates,panelSlices,stockLayout=assert(loadfile(root .. "/tools/visual/templates.lua"))(root, job)
local M, harness, epoch = {}, nil, 0
local sceneNo, last, nextSample = 0
local required, labels, seen, asserted = {}, {}, {}, {}
local lastAssertion, before, after, failed
local directClicks, inputTargets, dispatch, callbacks = {}, {}, nil, 0
local primary, beforeScene, clicked
local owner, sourceSkip
local function requireVisual(ok, message)
    if not ok then
        failed = failed or ("visual: " .. message)
        error(failed, 0)
    end
end

if job.verify then
    requireVisual(type(scenario) == "string" and review and review.cards, "missing reviewed scenario")
    for _, card in ipairs(review.cards) do
        local v = card.step.visual
        if v and not v.exclude then
            requireVisual(not required[card.step.id] and not labels[card.check], "ambiguous reviewed card")
            required[card.step.id], labels[card.check] = card, card
        end
    end
end

function M.source(folder, skip)
    owner = "Interface/AddOns/" .. folder .. "/"
    sourceSkip = skip
end

local function addonSource(location)
    if not owner or type(location) ~= "string" or location:sub(1, #owner) ~= owner then return false end
    local path = "/" .. location:sub(#owner + 1):lower():gsub(":%d+$", "")
    for _, skip in ipairs(sourceSkip or {}) do
        if path == skip or path:sub(1, #skip) == skip then return false end
    end
    return true
end

function M.clicking(frame)
    if not job.verify then return end
    if dispatch then
        requireVisual(dispatch == frame and not clicked, "uncorrelated click")
        clicked = true
        return
    end
    requireVisual(not inputTargets[frame], "direct click on reviewed input")
    directClicks[frame] = true
end

function M.callback(frame, handler)
    if job.verify and dispatch then
        requireVisual(dispatch == frame, "uncorrelated callback")
        if handler then
            requireVisual(primary == handler, "primary OnClick changed during dispatch")
            primary = nil
        end
        callbacks = callbacks + 1
    end
end

function M.finish()
    if not job.verify then return end
    requireVisual(not failed, failed or "verification failed")
    requireVisual(not before and not after, "unfinished checkpoint")
    for id in pairs(required) do requireVisual(seen[id], "missing visual checkpoint " .. id) end
end
local function slot(s, key, fallback)
    local v = s[key]
    if v and v[1] ~= nil then return v[1] end
    return fallback
end

local function intersect(clip, r)
    if not clip then return r end
    local x,y = math.max(clip[1],r[1]),math.max(clip[2],r[2])
    return {x,y,math.max(0,math.min(clip[1]+clip[3],r[1]+r[3])-x),
                math.max(0,math.min(clip[2]+clip[4],r[2]+r[4])-y)}
end

-- Turned or repeated coordinates (upper left, lower left, upper right, lower right) need all eight values. The second answer is
-- true when the corners are no parallelogram: the viewer places the fourth corner from the other three.
local function looped(uv)
    local out = uv[1]~=uv[3] or uv[5]~=uv[7] or uv[2]~=uv[6] or uv[4]~=uv[8]
    for i=1,8 do
        if type(uv[i])~="number" then return false end
        out = out or uv[i]<0 or uv[i]>1
    end
    return out, math.abs(uv[3]+uv[5]-uv[1]-uv[7])>1e-6 or math.abs(uv[4]+uv[6]-uv[2]-uv[8])>1e-6
end

-- The colors a gradient gives: { direction, first, last }, from left to right or from bottom to top. base: the solid color under it.
local function gradientOf(f, s, base)
    local call = (rawget(f,"calls") or {}).SetGradient
    if not call or call == s.gradientReplaced then return end
    local out = {call[1] == "VERTICAL" and "VERTICAL" or "HORIZONTAL"}
    for i = 2, 3 do
        local color, channels = call[i], {}
        if type(color) ~= "table" then return end
        for n, key in ipairs({"r","g","b","a"}) do
            local value = rawget(color,key)
            if value == nil and key == "a" then value = 1 end
            if type(value) ~= "number" then return end
            channels[n] = value * (base and base[n] or 1)
        end
        out[i] = channels
    end
    return out
end

-- The shadow of a text in scene units: { right, down, r, g, b, a }, false for none, nil when the game font's own shadow was not read.
local function shadowOf(W, s, font, named, z, kind)
    -- Classic Era never draws the shadow of a text that has only SetFont and no font object, although its getters answer (measured, gap W7).
    if not named and kind ~= "EditBox" and M.frames.surface.client == "era" then return false end
    local function numbers(value) return value and type(value[1]) == "number" and value or nil end
    local offset, color = numbers(s.ShadowOffset), numbers(s.ShadowColor)
    local made = type(font) == "table" and rawget(font,"shadowOffset") and font
    local stock = made and rawget(made,"stockShadow")
    if made and stock == nil then stock = (M.frames.fonts or {})[rawget(made,"fontName") or ""] ~= nil end
    -- A game font has the shadow that the addon gave it, else the measured one.
    local widget = type(font) == "table" and W[font]
    local name = type(named) == "string" and named or made and rawget(made,"fontName") or widget and harness.widgetName(font)
    local measured = (made and not stock or not name) and {} or (M.frames.fontShadows or {})[name] or {}
    local fontOffset = widget and numbers((widget.s9 or {}).ShadowOffset) or measured[1] and measured
    local fontColor = widget and numbers((widget.s9 or {}).ShadowColor) or measured[3] and {measured[3],measured[4],measured[5],measured[6]}
    if not offset then
        if made and not stock then offset, color = made.shadowOffset, color or made.shadowColor
        elseif fontOffset then offset, color = fontOffset, color or fontColor
        elseif not (made or named) then return false
        elseif not color then return
        else offset = {1,-1} end
    end
    color = color or fontColor or made and numbers(made.shadowColor) or {0,0,0,1}
    local x, y, alpha = offset[1], offset[2] or 0, color[4] or 1
    if x == 0 and y == 0 or alpha == 0 then return false end
    return {x*z, -y*z, color[1], color[2] or 0, color[3] or 0, alpha}
end

-- Whether an addon's edit box has no input box art: no template, or none of its templates is a stock input box.
local function plainBox(names, depth)
    if type(names) ~= "string" then return true end
    for name in names:gmatch("[^,%s]+") do
        local def = M.frames.addonTemplates and M.frames.addonTemplates[name]
        if def then
            if (depth or 0) < 20 and not plainBox(def.inherits, (depth or 0) + 1) then return false end
        elseif name:find("Input") or name:find("SearchBox") then return false end
    end
    return true
end

local function snapshot(W, rect, scale, level, strata, size, mouse)
    local frames = M.frames
    -- The font that draws the text of a widget, as { path, size }, and its font object. The size places what is anchored to the text too.
    local function fontOf(f, enabled)
        local w, s, label = W[f], W[f].s9 or {}, W[W[f].buttonLabel]
        local font=w.font or label and label.font
        local obj=slot(s,"FontObject") or label and slot(label.s9 or {},"FontObject")
        if rawget(f,"template")=="PanelTabButtonTemplate" then
            local style=not enabled and "DisabledFont" or frames.st.hovered==f and "HighlightFont" or "NormalFont"
            -- A button style set by the addon precedes the inherited XML label font.
            obj=slot(s,style.."Object") or obj or stockTab[style]
        end
        if type(obj)=="string" then
            -- Font names can have recorded metrics even when the global is absent.
            local ref=rawget(_G,obj)
            if not W[ref] then font=font or (frames.fonts or {})[obj] end
            obj=ref
        end
        if type(obj)=="table" and W[obj] then
            font=font or W[obj].font or (frames.fonts or {})[harness.widgetName(obj)]
        elseif not font and type(obj)=="table" then
            -- CreateFont stores its metrics outside the widget registry.
            -- Inspect fields directly so capture never calls an addon getter.
            local path,height=rawget(obj,"fontPath"),rawget(obj,"fontSize")
            if type(path)=="string" and type(height)=="number" and height>0 and height<math.huge then
                font={path,height}
            end
        end
        return font or (frames.fonts or {})[rawget(f,"template")],obj
    end
    local function textSize(f)
        local font=fontOf(f)
        return font and tonumber(font[2]) or size(f)
    end
    local memo, ids, nodes, byId, targets, eligible = {textSize=textSize}, {}, {}, {}, {}, {}
    local owners, ownerById = {}, {}
    local screen = assert(rect(rawget(_G, "UIParent"),0,memo), "visual capture needs UIParent")
    local function bounds(f) return rect(f, 0, memo) end
    local function endpoint(anchor,parent,z)
        if not anchor then return end
        local point,relative = anchor[1] or "CENTER",anchor[2] or parent
        local r = bounds(relative)
        if not r then return end
        local x = point:find("LEFT") and 0 or point:find("RIGHT") and 1 or .5
        local y = point:find("BOTTOM") and 0 or point:find("TOP") and 1 or .5
        return r.l+x*r.w+(anchor[3] or 0)*z,screen.h-r.b-y*r.h-(anchor[4] or 0)*z
    end
    for i, f in ipairs(frames) do
        ids[f] = epoch * 1000000 + i
        if W[f] and W[f].scrollChild then bounds(W[f].scrollChild) end -- placed by its scroll frame, so it counts as anchored
    end
    -- Resolve missing XML atlas art and size in the observer's memo, leaving every live region untouched.
    local tabParts, tabArt, tabFront = {}, {}, {}
    if #stockTabParts > 0 then
        for _, tab in ipairs(frames) do
            if rawget(tab,"kind") == "Button" and rawget(tab,"template") == "PanelTabButtonTemplate" then
                for _, part in ipairs(stockTabParts) do
                    local f = rawget(tab,part.key)
                    if W[f] and W[f].parent == tab then memo[f] = nil end
                end
                -- The pinned XML lists the side regions before the center and highlight regions anchored to them.
                local backgrounds = 0
                for _, part in ipairs(stockTabParts) do
                    local f = rawget(tab,part.key)
                    local w = W[f]
                    if w and w.parent == tab and rawget(f,"kind") == "Texture" then
                        tabParts[f] = part
                        local s, calls = w.s9 or {}, rawget(f,"calls") or {}
                        local recorded = frames.recordedWidgetState and frames.recordedWidgetState[f] or {}
                        if not (recorded.atlas or s.atlas or w.texture or s["ColorTexture!"] or calls.SetAtlas or calls.SetTexture or calls.SetColorTexture) then
                            tabArt[f] = part
                            if part.layer == "BACKGROUND" and harness.visible(f) then backgrounds = backgrounds + 1 end
                            local info, points = part.info, s.points
                            if info and info.width and info.height and part.art and part.art.useAtlasSize
                                and points and points[1] and w.h == nil then
                                local anchor = points[1].point
                                local side = #points == 1 and (anchor=="TOPLEFT" or anchor=="TOPRIGHT")
                                -- Both top anchors determine the span of a tiled center. Its atlas only supplies height.
                                local span = #points == 2 and anchor=="TOPLEFT" and points[2].point=="TOPRIGHT"
                                local r = (side or span) and bounds(f)
                                if r and r.h == 0 then
                                    local z = scale(f)
                                    local width = side and w.w == nil and r.w == 0 and info.width*z or r.w
                                    memo[f] = { l=r.l-(anchor=="TOPRIGHT" and width-r.w or 0), b=r.b-info.height*z,
                                        w=width, h=info.height*z }
                                end
                            end
                        end
                    end
                end
                -- Inferred from the two 71542 panel images (71619 has the same XML). When both skins
                -- are visible, the gold ends cover the dark ones. The center
                -- strips retain XML order. Never change the real draw layer.
                if backgrounds == 6 and (frames.surface.build == "1.60.1.71542"
                        or frames.surface.build == "1.60.1.71619") then
                    tabFront[rawget(tab,"LeftActive")] = true
                    tabFront[rawget(tab,"RightActive")] = true
                end
            end
        end
    end
    -- The frame under the mouse: the one of ctx.hover while the cursor is on it, else the one that the cursor points at.
    local pointed = frames.st.hovered
    if harness.state9.cursorPixels() and not (pointed and harness.state9.X.IsMouseOver(pointed)) then pointed = harness.state9.mouseFoci()[1] end
    -- A frame that passes the mouse motion on puts the mouse over its parent too.
    local under = {}
    while pointed and not under[pointed] do
        under[pointed] = true
        local w = W[pointed]
        pointed = w and slot(w.s9 or {}, "PropagateMouseMotion", false) and w.parent
    end
    local controlKinds = {button="Button", checkbutton="CheckButton", editbox="EditBox", slider="Slider"}
    for _, f in ipairs(frames) do
        local w = W[f]
        if w and not w.censusPlaceholder and not harness.guessedKeys[f] and f ~= rawget(_G,"UIParent") then
            local s, parent = w.s9 or {}, w.parent
            local recorded = frames.recordedWidgetState and frames.recordedWidgetState[f] or {}
            local kind, text = rawget(f,"kind"), rawget(f,"text")
            if kind then kind = controlKinds[kind:lower()] or kind end
            if w.buttonLabel then text = rawget(w.buttonLabel,"text") end
            if type(text) ~= "string" and type(text) ~= "number" then text = nil end
            -- A stock frame that has only the place of its XML is no part of the picture until code moves it.
            local anchored = s.points and #s.points > 0 and not w.xmlPlaced or memo[f] or s.StartPoint
            local visible = harness.visible(f)
            local art = tabArt[f]
            local part = tabParts[f]
            local parentState = W[parent] and W[parent].s9
            local highlight = parentState and parentState.parts and parentState.parts.Highlight
            if highlight == nil and parent then highlight = rawget(parent, "HighlightTexture") end
            local buttonKind = parent and rawget(parent, "kind")
            buttonKind = buttonKind and controlKinds[buttonKind:lower()]
            local buttonHighlight = (buttonKind == "Button" or buttonKind == "CheckButton") and kind == "Texture" and highlight == f
            -- The game draws the HIGHLIGHT layer of any frame only while the mouse is over the frame, or its highlight is locked (#1218).
            local region = kind == "Texture" or kind == "FontString" or kind == "Line"
            local layerHighlight = region and slot(s,"DrawLayer",part and part.layer) == "HIGHLIGHT"
            -- EnableDrawLayer("HIGHLIGHT") shows it without the mouse. DisableDrawLayer gives it back to the mouse (key binding rows do both).
            local highlightHidden = (buttonHighlight or layerHighlight) and visible and not (parent and under[parent])
                and not slot(parentState or {}, "HighlightLocked", false) and not (parentState and parentState["layer:HIGHLIGHT"])
            if highlightHidden then visible = false end
            local annotated = text or w.texture or recorded.atlas or s.atlas or s["ColorTexture!"]
            -- Hidden census trees and recycled children have no pixels. Keep the explicit
            -- hide on the widget itself, including its identity for later comparisons.
            local hidden = highlightHidden or not rawget(f,"shown") and ids[f] > M.initial and (not parent or harness.visible(parent))
            if kind and kind ~= "Font" and (visible or hidden) and (anchored or (annotated and not harness.blizzardFrames[f])) then
                local r = bounds(f)
                region = region or kind=="MaskTexture"
                local owner = region and parent or f
                local n = {id=ids[f], approx=w.visualApprox, parent=ids[parent], name=harness.widgetName(f), kind=kind,
                    shown=visible, alpha=harness.state9.X.GetEffectiveAlpha(f), level=level(owner), strata=strata(owner)}
                owners[owner] = owners[owner] or ids[owner] or ids[f]
                ownerById[n.id] = owner
                if not region then
                    n.mouse = slot(s,"MouseEnabled",mouse(f))
                    if n.mouse or s.mouseWheelEnabled then
                        local insets = s.HitRectInsets or (rawget(f,"calls") or {}).SetHitRectInsets
                        if insets then
                            local z = scale(f)
                            n.hitInsets = {insets[1]*z, insets[2]*z, insets[3]*z, insets[4]*z}
                        end
                    end
                    n.wheel = s.mouseWheelEnabled
                    n.enabled = slot(s,"Enabled",true)
                    n.keyboard = s.keyboardEnabled or kind=="EditBox"
                    if kind=="EditBox" and not harness.blizzardFrames[f] and plainBox(rawget(f,"template")) then n.plain=true end
                    if w.checked ~= nil then n.checked=w.checked end
                end
                if r then
                    n.x,n.y,n.w,n.h = r.l,screen.h-r.b-r.h,r.w,r.h
                else
                    n.approx="Unresolved anchor"
                end
                if s.DrawLayer then n.layer,n.sub=s.DrawLayer[1],s.DrawLayer[2] end
                if w.color then n.color={w.color[1],w.color[2],w.color[3],1} end
                if kind=="Texture" or kind=="MaskTexture" or kind=="Line" then
                    local c = s["ColorTexture!"] or (rawget(f,"calls") or {}).SetColorTexture
                    if c == w.colorReplaced then c=nil end -- a file or an atlas came after the solid color
                    if c then n.color={c[1],c[2],c[3],c[4] or 1} end
                    n.gradient=gradientOf(f,s,c and n.color)
                    if n.gradient and not c then n.color=nil end -- the gradient replaced the vertex color
                    if c then -- the vertex color multiplies the solid color, which replaced a file or an atlas
                        if w.color and not n.gradient then for i=1,3 do n.color[i]=(n.color[i] or 0)*w.color[i] end end
                    else
                        if type(w.texture)=="string" or type(w.texture)=="number" then n.texture=w.texture end
                        n.atlas=not w.atlasReplaced and (recorded.atlas or s.atlas) or nil
                        -- SetStatusBarTexture also takes the name of an atlas. A file has a folder.
                        if w.atlasReplaced and type(w.texture)=="string" and w.texture~="" and not w.texture:find("[/\\]") then
                            n.atlas,n.texture=w.texture,nil
                        end
                    end
                    if part and part.layer == "BACKGROUND" then n.panelSlice=true end
                    -- The 71313 sheet contains two tiled strips absent from its census.
                    -- Replace only the generic 16-unit height on an original stock center.
                    if part and part.atlas == n.atlas and not part.info and w.h == 16 and n.h
                        and frames.surface.build == "1.15.9.71313" and not w.texture and not s.texCoord then
                        if part.key == "MiddleActive" then n.h = 42 * scale(f)
                        elseif part.key == "Middle" or part.key == "MiddleHighlight" then n.h = 36 * scale(f) end
                    end
                    if art then
                        n.atlas = art.atlas
                        n.tabFront = tabFront[f]
                        local note = art.info and "Estimated tab artwork from recorded atlas" or "Missing recorded tab atlas dimensions"
                        n.approx = n.approx and n.approx..", "..note or note
                        if art.art and art.art.alpha and w.alpha == nil then n.alpha=n.alpha*art.art.alpha end
                    end
                    if kind=="Line" then
                        local z=scale(f)
                        local x,y=endpoint(s.StartPoint,parent,z)
                        local u,v=endpoint(s.EndPoint,parent,z)
                        if x and u then
                            local width=slot(s,"Thickness",1)*z
                            n.x,n.y=math.min(x,u)-width,math.min(y,v)-width
                            n.w,n.h=math.abs(x-u)+2*width,math.abs(y-v)+2*width
                            n.line={x-n.x,y-n.y,u-n.x,v-n.y,width}
                            n.approx=nil
                        end
                    end
                    -- A color without a file, an atlas or a solid color under it paints nothing.
                    if kind=="Texture" and not (c or n.texture or n.atlas) then n.color,n.gradient=nil,nil end
                    local uv=s.texCoord
                    if uv then
                        n.uv={uv[1],uv[5],uv[2],uv[4]}
                        local eight,skewed = looped(uv)
                        if eight and not n.atlas then
                            n.uv8={unpack(uv,1,8)}
                            if skewed and n.texture then n.approx=(n.approx and n.approx..", " or "").."Skewed texture coordinates" end
                        end
                    end
                    -- Fill absent UVs only for the original XML texture on its named button part.
                    if not uv and n.texture and parent and rawget(parent,"template")=="UIPanelButtonTemplate" then
                        for key,art in pairs(panelSlices) do
                            if rawget(parent,key)==f and n.texture==art.file then
                                n.uv,n.panelSlice=art.uv,true
                                break
                            end
                        end
                    end
                end
                if text and text ~= "" and not (W[parent] and (W[parent].buttonLabel==f or W[parent].editBoxLabel==f)) then
                    local label,template=W[w.buttonLabel],rawget(f,"template")
                    if template=="PanelTabButtonTemplate" then n.approx=n.approx or "Estimated tab artwork and text width" end
                    local font,obj=fontOf(f,n.enabled)
                    -- FontStyles.xml supplies this color when the label has no override.
                    if not n.color and ((obj and (obj==rawget(_G,"GameFontNormal") or obj==rawget(_G,"GameFontNormalSmall")))
                        or template=="UIPanelButtonTemplate" or template=="PanelTabButtonTemplate") then
                        local color=rawget(_G,"NORMAL_FONT_COLOR")
                        if type(color)=="table" then
                            local r,g,b=rawget(color,"r"),rawget(color,"g"),rawget(color,"b")
                            if type(r)=="number" and type(g)=="number" and type(b)=="number" then n.color={r,g,b,1} end
                        end
                    end
                    local from=label and label.s9 or s
                    if obj==from.initialFont then obj=nil end
                    local named=obj or template or label and rawget(w.buttonLabel,"template")
                    if type(named)=="string" then named=rawget(_G,named) or named end
                    n.shadow=shadowOf(W,from,named,named,scale(f),kind)
                    n.wrap=recorded.wordWrap
                    if kind=="EditBox" then n.wrap=slot(s,"MultiLine",false) end
                    if n.wrap==nil then n.wrap=slot(s,"WordWrap",kind=="FontString" and slot(s,"MaxLines")~=1) end
                    n.text=tostring(text)
                    n.font=font and font[1] or "Fonts\\FRIZQT__.TTF"
                    n.size=(font and tonumber(font[2]) or size(f))*scale(f)
                    n.align=slot(s,"JustifyH",kind=="EditBox" and "LEFT" or "CENTER")
                    n.valign=slot(s,"JustifyV","MIDDLE")
                    if r and r.textSized then
                        n.intrinsicX=r.textGrow or nil
                        n.approx="Estimated intrinsic text size"
                    end
                end
                local p = parent
                for _=1,32 do
                    if not W[p] then break end
                    if W[p].scrollChild or slot(W[p].s9 or {},"ClipsChildren") then
                        local b=bounds(p)
                        if b then n.clip=intersect(n.clip,{b.l,screen.h-b.b-b.h,b.w,b.h}) end
                    end
                    p=W[p].parent
                end
                nodes[#nodes+1],byId[n.id],targets[n.id]=n,n,f
                if job.verify and addonSource(w.sourceLocation) then
                    local ancestor = f
                    for _=1,32 do
                        if ancestor == rawget(_G,"UIParent") then eligible[n.id]=true; break end
                        ancestor = W[ancestor] and W[ancestor].parent
                        if not ancestor then break end
                    end
                end
            end
        end
    end
    local ranks = harness.state9.visualStack(owners)
    -- Census-only parents can be allocated in a different order between loads.
    -- Keep their names, never a dangling ID that the inspector cannot resolve.
    for _, n in ipairs(nodes) do
        n.stack = ranks[ownerById[n.id]]
        if n.parent and not byId[n.parent] then
            n.parentName=harness.widgetName(W[targets[n.id]].parent)
            n.parent=nil
        end
    end
    M.targets,M.byId,M.eligible=targets,byId,eligible
    local display = frames.st.character and frames.st.character.state().screen
    local pixelScale = display and display.height and screen.h > 0 and display.height/screen.h or nil
    return {width=math.floor(screen.w+.5),height=math.floor(screen.h+.5),pixelScale=pixelScale,nodes=nodes}
end

local function append(entry)
    local out=assert(open(job.path,"ab"))
    assert(out:write(json.Encode(entry),"\n"))
    assert(out:close())
end

function M.prepare(H, st)
    assert(st.frames.l9,"visual capture requires level 9")
    harness,M.frames=H,st.frames
    stockTabParts,stockTab=stockLayout(st.frames)
    if #stockTabParts > 0 then
        -- The harness shares the decoded bundled atlas recordings between runs.
        local recordings = H.recordedData(job.client,nil,st.frames.surface.build)
        local atlases = recordings and recordings.atlases or {}
        for _, part in ipairs(stockTabParts) do part.info=atlases[part.atlas] end
    end
    epoch=epoch+1
    M.initial=epoch*1000000+#st.frames
    if epoch==1 then append({name=name,build=st.frames.surface.build}) end
    if job.interval then
        nextSample=st.now+job.interval
        st.sampleVisual=function()
            if st.now>=nextSample then
                nextSample=nextSample+(math.floor((st.now-nextSample)/job.interval)+1)*job.interval
                M.take(st,"interval")
            end
        end
    end
    templates(H, st)
end

local function send(value)
    local f=assert(open(job.path..".tmp","wb"))
    assert(f:write(json.Encode(value)))
    assert(f:close())
    assert(rename(job.path..".tmp",job.path..".ready"))
end

-- A load-on-demand sibling need not appear in the main TOC. Bind its
-- sources before the runner compiles them, without creating a scene.
function M.dependency(addon)
    if not job.verify then return end
    send({dependency=addon})
    local ack = json.Decode(assert(stdin:read("*l"), "Verification interrupted"))
    requireVisual(ack and ack.op == "resume", "dependency not verified")
end

local function inside(x,y,l,t,w,h)
    return l and x>=l and y>=t and x<l+w and y<t+h
end

local function pointerTarget(scene,x,y,wheel)
    local candidates = {}
    for _, node in ipairs(scene.nodes) do
        if (wheel and node.wheel or not wheel and node.mouse) and node.shown and node.x then
            local l,r,t,b = unpack(node.hitInsets or {0,0,0,0})
            if inside(x,y,node.x+l,node.y+t,node.w-l-r,node.h-t-b)
                and (not node.clip or inside(x,y,unpack(node.clip))) then
                candidates[#candidates+1]=M.targets[node.id]
            end
        end
    end
    return harness.state9.topVisual(candidates)
end

local function validateInput(e, scene)
    if e.op=="advance" or e.op=="leave" then return end
    local f,n=M.targets[e.id],M.byId[e.id]
    assert(f and n.shown,"Control is hidden or stale")
    if e.op=="type" or e.op=="key" then
        assert(n.alpha>0 and n.enabled and n.keyboard,"Control does not accept keyboard input")
        if e.op=="type" then assert(n.kind=="EditBox","Expected an edit box") end
    else
        local hit=pointerTarget(scene,e.x,e.y,e.op=="scroll")
        assert(hit==f,"Pointer target is obscured, clipped or stale")
        if e.op~="hover" then assert(n.enabled,"Control is disabled") end
    end
    return f,n
end

local function dispatchInput(ctx, e, f, n)
    if e.op=="advance" then return ctx.advance(e.seconds) end
    if e.op=="leave" then return ctx.leave() end
    if e.op=="type" then return ctx.type(f,e.text) end
    if e.op=="key" then
        if e.key=="ENTER" and n.kind=="EditBox" then return ctx.type(f,"",true) end
        return ctx.key(f,e.key)
    end
    if e.op=="hover" then return ctx.hover(f) end
    if e.op=="scroll" then return ctx.scroll(f,e.delta) end
    if e.op=="drag" then return ctx.drag(f,e.dx,e.dy,e.button) end
    if n.kind=="EditBox" then ctx.type(f,"") end
    return ctx.click(f,e.button)
end

local function input(ctx, e, scene)
    return dispatchInput(ctx,e,validateInput(e,scene))
end

function M.pause(st,ctx,scene,label)
    if M.resumed then return false end
    M.resumed=true
    local changed=false
    local failure
    while true do
        send({name=name,build=st.frames.surface.build,scene=scene,label=label,time=st.now,error=failure})
        local event=assert(json.Decode(assert(stdin:read("*l"),"Browser session interrupted")))
        if event.op=="resume" then return changed end
        local ok,f,n=pcall(validateInput,event,scene)
        if ok then
            local dispatched, result = pcall(function()
                dispatchInput(ctx,event,f,n)
                return M.take(st,"input",event.op)
            end)
            if not dispatched then
                -- A callback can mutate the client before throwing. Reusing the
                -- old scene or dropping this input from a recording is unsafe.
                send({fatal=true,error=tostring(result)})
                error(result,0)
            end
            if event.op~="hover" and event.op~="leave" and event.op~="advance" then changed=true end
            failure=nil
            scene=result
        else
            failure=tostring(f)
        end
    end
end

local function checked(label, encoded, st)
    requireVisual(not after, "missing after checkpoint before assertion " .. tostring(label))
    local card = labels[label]
    if before then
        requireVisual(before == card, "before checkpoint followed by wrong assertion")
        if beforeScene then
            requireVisual(beforeScene.encoded == encoded and beforeScene.epoch == epoch and beforeScene.time == st.now,
                "before checkpoint must match its assertion scene")
            beforeScene = nil
        end
        before = nil
    end
    if card then
        requireVisual(not asserted[card], "repeated assertion")
        asserted[card] = true
        local v = card.step.visual
        if v.at == "before" then
            requireVisual(seen[card.step.id], "missing before checkpoint " .. card.step.id)
        else
            requireVisual(not seen[card.step.id], "repeated assertion")
            after = card
        end
    end
    lastAssertion = {label=label, encoded=encoded, epoch=epoch, time=st.now}
end

local function visibleState(scene, targetId)
    local visible = {}
    for _, n in ipairs(scene.nodes) do
        -- Template button chrome changes on mouse-up even for an empty handler.
        if M.eligible[n.id] and not (n.parent == targetId and n.kind == "Texture")
            and n.shown and n.alpha > 0 and n.x and n.w > 0 and n.h > 0 then
            local rect = intersect(n.clip, {n.x,n.y,n.w,n.h})
            local area = intersect(rect, {0,0,scene.width,scene.height})
            if area[3]>0 and area[4]>0 and (n.text or n.texture or n.atlas or n.color or n.checked) then
                visible[#visible+1] = {rect=area, text=n.text, texture=n.texture, atlas=n.atlas,
                    color=n.color, checked=n.checked, alpha=n.alpha}
            end
        end
    end
    return json.Encode(visible)
end

local function verify(st, ctx, scene, encoded, label, bindings, sceneId)
    local card = required[label]
    requireVisual(card and not seen[label], "unknown or repeated checkpoint " .. label)
    requireVisual(not before, "checkpoint before prior assertion")
    local v = card.step.visual
    if v.at == "after" then
        requireVisual(after == card and lastAssertion and lastAssertion.label == card.check
            and lastAssertion.encoded == encoded and lastAssertion.epoch == epoch and lastAssertion.time == st.now,
            "after checkpoint must match its assertion scene")
        after = nil
    else
        requireVisual(not after, "missing previous after checkpoint")
        before = card
        if not v.input then beforeScene = {encoded=encoded, epoch=epoch, time=st.now} end
    end
    requireVisual(type(bindings) == "table", "checkpoint needs target bindings")
    local frame = bindings[v.target]
    for alias in pairs(bindings) do requireVisual(alias == v.target, "unexpected target alias") end
    requireVisual(type(frame) == "table", "missing target binding")
    local targetId
    for id, target in pairs(M.targets) do
        if target == frame then
            requireVisual(not targetId, "ambiguous target identity")
            targetId = id
        end
    end
    requireVisual(targetId and M.eligible[targetId], "target is stale, detached or not addon-created")
    local node = M.byId[targetId]
    requireVisual(node.shown and node.alpha > 0 and node.x and node.w > 0 and node.h > 0, "target has no visible bounds")
    if v.input then
        requireVisual(not directClicks[frame], "direct click before reviewed input")
        primary = (rawget(frame,"scripts") or {}).OnClick
        requireVisual(type(primary) == "function", "missing primary OnClick")
        inputTargets[frame] = true
    end
    for _, check in ipairs(v.checks) do
        if check.kind == "receivesPointer" then
            requireVisual(pointerTarget(scene,node.x+node.w/2,node.y+node.h/2,false) == frame, "Pointer target is obscured, clipped or stale")
        end
    end
    send({name=name, build=st.frames.surface.build, scene=scene, label=label, time=st.now,
        scenario=scenario, targetId=targetId})
    local e = assert(json.Decode(assert(stdin:read("*l"), "Browser session interrupted")))
    requireVisual(type(e) == "table" and e.op ~= "abort", "browser blocked checkpoint " .. label)
    local fresh = harness.state9.inspect(snapshot)
    requireVisual(json.Encode(fresh) == encoded and M.targets[targetId] == frame and M.eligible[targetId], "target changed since browser observation")
    if v.input then
        requireVisual(e.op == "click" and e.id == targetId and e.button == "LeftButton"
            and type(e.x) == "number" and type(e.y) == "number"
            and math.abs(e.x - (node.x + node.w/2)) <= 1
            and math.abs(e.y - (node.y + node.h/2)) <= 1, "expected browser center click on bound target")
        local facts = #ctx.reports()
        local prior = visibleState(fresh, targetId)
        dispatch, callbacks, clicked = frame, 0, false
        local ok, err = pcall(input, ctx, e, fresh)
        dispatch = nil
        requireVisual(ok, tostring(err))
        requireVisual(not primary, "primary OnClick did not run")
        requireVisual(callbacks == v.input.callbacks, "unexpected OnClick callback count " .. callbacks)
        local changed = M.take(st, "input", e.op)
        requireVisual(#ctx.reports() > facts or prior ~= visibleState(changed, targetId), "click had no observed effect")
    else
        requireVisual(e.op == "resume", "read-only visual checkpoint received input")
    end
    seen[label] = true
    append({kind="verified", label=label, time=st.now, scene=sceneId, scenario=scenario,
        targetId=targetId, callbacks=v.input and callbacks or nil})
    return v.input ~= nil
end

function M.take(st, kind, label, ctx, bindings)
    local scene=harness.state9.inspect(snapshot)
    local encoded=json.Encode(scene)
    local step={kind=kind,label=label or kind,time=st.now,scene=sceneNo-1}
    if encoded~=last then
        step.scene,step.data=sceneNo,scene
        sceneNo,last=sceneNo+1,encoded
    end
    append(step)
    if kind=="input" then return scene end
    if job.verify then
        if kind=="assert" then checked(label, encoded, st) end
        if ctx then return verify(st, ctx, scene, encoded, label, bindings, step.scene) end
        return false
    end
    if ctx and job.pause==label then return M.pause(st,ctx,scene,label) end
    return false
end

return M
