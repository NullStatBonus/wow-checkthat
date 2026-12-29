-- Blizzard_Menu/Compositor.lua, shared by Classic and Mainline.
local st,installed,era=...
local function bind(name,methods,live)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path]
            or live and st.installedFrom[path]=="blizzard-ui" then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_compositor.lua"
            installed[#installed+1]=path
        end
    end
end
local dummy,textures,fonts
local pools={}
local function defaults(r)
    r:SetToDefaults()
    -- Native SetToDefaults clears widget state that the census method leaves intact.
    if rawget(r,"scripts") then
        for ev in pairs(r.scripts) do r.scripts[ev]=nil end -- the same table: it reports a new OnUpdate to the clock (H.scriptTable)
        r.hooks={}
    end
    r:ClearAllPoints()
    r:SetAlpha(1)
    local kind=r:GetObjectType()
    if kind=="Texture" then
        r:SetAtlas(nil)
        r:SetTexture(nil)
        r:SetVertexColor(1,1,1,1)
        r:SetTexCoord(0,1,0,1)
    elseif kind=="FontString" or kind=="EditBox" then r:SetText("") end
end
local function reset(pool,r,new)
    defaults(r)
    r:Hide()
    if not new then r:SetParent(dummy) end
end
local function initialize()
    if dummy then return end
    dummy=CreateFrame("Frame")
    dummy:Hide()
    textures=CreateTexturePool(dummy,"ARTWORK",7,nil,reset)
    fonts=CreateFontStringPool(dummy,"ARTWORK",7,nil,reset)
end
local forbidden={SetForbidden=true,CreateTexture=true,CreateMaskTexture=true,CreateFontString=true,
    CreateAnimationGroup=true,CreateLine=true}
local redirect={"AttachTexture","AttachFontString","AttachFrame","AttachTemplate","NewTicker"}
local function wrap(c,r)
    local kind=r:GetObjectType()
    local original=getmetatable(r)
    local frame=kind~="Texture" and kind~="FontString"
    local values={}
    if frame then
        for _,key in ipairs(redirect) do
            values[key]=function(...) return c[key](c,...) end
        end
    end
    c.original[r]=original
    c.replacedMetatables[#c.replacedMetatables+1]=r
    setmetatable(r,{__newindex=values,__index=function(self,key)
        if frame and forbidden[key] or kind=="FontString" and key=="SetFont" then
            assertsafe(false,("Use of function '%s' is disallowed. (Index)"):format(key))
            return function() assertsafe(false,("Use of function '%s' is disallowed (Call)."):format(key)) end
        end
        if values[key]~=nil then return values[key] end
        if type(original.__index)=="function" then return original.__index(self,key) end
        return original.__index[key]
    end})
end
local function configure(c,r)
    defaults(r)
    r:SetSize(1,1)
    local kind=r:GetObjectType()
    if kind=="Texture" then r:SetDrawLayer("ARTWORK")
    elseif kind=="FontString" or kind=="EditBox" then
        r:SetFontObject("GameFontHighlight")
        r:SetTextColor(1,1,1,1)
        r:SetWidth(150)
        if kind=="FontString" then
            r:SetMaxLines(1)
            r:SetJustifyH("LEFT")
            r:SetJustifyV("MIDDLE")
        end
    elseif kind=="StatusBar" then r:SetColorFill(1,1,1,1) end
    wrap(c,r)
end
local comp={}
function comp:Init(target)
    initialize()
    self.replacedMetatables,self.attachments,self.original,self.pools={},{},{},{}
    self.target=target
    wrap(self,target)
end
function comp:GetBase() return self.target end
function comp:ClearTicker()
    if self.ticker then self.ticker:Cancel(); self.ticker=nil end
end
function comp:NewTicker(parent,seconds,fn)
    self:ClearTicker()
    self.ticker=C_Timer.NewTicker(seconds,fn)
end
local function acquire(c,parent,pool)
    local r=pool:Acquire()
    c.attachments[#c.attachments+1]=r
    c.pools[r]=pool
    r:SetParent(parent)
    return r
end
function comp:CreateWithPool(parent,pool)
    local r=acquire(self,parent,pool)
    configure(self,r)
    r:Show()
    return r
end
function comp:AttachTexture(parent) return self:CreateWithPool(parent,textures) end
function comp:AttachFontString(parent) return self:CreateWithPool(parent,fonts) end
local function attach(c,parent,key,template)
    -- The generic harness frame factory omits type selection and release. Use
    -- typed pools so callers can reuse the same object and its XML dimensions.
    if not pools[key] then
        local info=st.frames.templates8[key]
        local kind=info and info.type or (template and "Frame" or key)
        local function resetFrame(pool,r,new)
            if new then pool.width,pool.height=r:GetSize() end
            reset(pool,r,new)
            if template then r:SetSize(pool.width,pool.height) end
        end
        pools[key]=CreateFramePool(kind,dummy,(template or info) and key or nil,resetFrame)
    end
    local r=acquire(c,parent,pools[key])
    r:SetFrameStrata(parent:GetFrameStrata())
    r:Show()
    if not template then configure(c,r) end
    return r
end
function comp:AttachFrame(parent,kind) return attach(self,parent,kind,false) end
function comp:AttachTemplate(parent,template) return attach(self,parent,template,true) end
local function clear(c,detach)
    c:ClearTicker()
    for _,r in ipairs(c.replacedMetatables) do
        if detach or r~=c.target then
            setmetatable(r,c.original[r])
            c.original[r]=nil
        end
    end
    for _,r in ipairs(c.attachments) do
        c.pools[r]:Release(r)
        c.pools[r]=nil
    end
    c.attachments={}
    c.replacedMetatables=detach and {} or {c.target}
end
function comp:Clear() clear(self,false) end
function comp:Detach() securecallfunction(clear,self,true) end
-- The configured factory closes over a private mixin and pools. Route it and
-- direct mixin calls through the same reset path to avoid stale anchors.
bind("CompositorMixin",comp,true)
bind("CompositorMixin.__index",comp,true)
CompositorMixin.__index=CompositorMixin
bind(nil,{CreateCompositor=function(target)
    local c=setmetatable({},CompositorMixin)
    c:Init(target)
    return c
end},true)

-- Blizzard_Menu/MenuTemplates.lua and its Classic and Mainline overrides.
local function intrinsic(f) return f.intrinsic=="DropdownButton" end
local function validate(f)
    assertsafe(IsDropdownButtonIntrinsic(f),function(frame)
        return ("%s element is not a DropdownButton."):format(frame:GetDebugName())
    end,f)
end
local function arrow(b)
    local prefix=era and "common-dropdown-classic-a-buttonDown" or "common-dropdown-a-button"
    if not b:IsEnabled() then return prefix.."-disabled" end
    if b:IsDownOver() then return prefix.."-pressedhover" end
    if b:IsOver() then return prefix.."-hover" end
    if b:IsDown() then return prefix.."-pressed" end
    if not era and b:IsMenuOpen() then return prefix.."-open" end
    return prefix
end
bind(nil,{IsDropdownButtonIntrinsic=intrinsic,ValidateIsDropdownButtonIntrinsic=validate,
    GetWowStyle1ArrowButtonState=arrow})
local dropdown={}
function dropdown:OnLoad()
    ValidateIsDropdownButtonIntrinsic(self)
    ButtonStateBehaviorMixin.OnLoad(self)
    DropdownSelectionTextMixin.OnLoad(self)
end
function dropdown:GetArrowAtlas() return GetWowStyle1ArrowButtonState(self) end
function dropdown:OnButtonStateChanged()
    local color=self:IsEnabled() and HIGHLIGHT_FONT_COLOR or DISABLED_FONT_COLOR
    self.Text:SetTextColor(color:GetRGB())
    self.Arrow:SetAtlas(self:GetArrowAtlas(),TextureKitConstants.UseAtlasSize)
end
if era then
    function dropdown:OnSizeChanged(width)
        local atlas="common-dropdown-classic-textholder"
        self.Background:SetAtlas(width<=100 and atlas.."-small" or atlas,TextureKitConstants.UseAtlasSize)
    end
    bind("WowStyle1ArrowDropdownMixin",{OnButtonStateChanged=function(self)
        self.Arrow:SetAtlas(GetWowStyle1ArrowButtonState(self),TextureKitConstants.UseAtlasSize)
    end})
else
    local inset={left=8,top=8,right=8,bottom=15}
    local padding={width=20,height=0}
    bind("MenuStyle1Mixin",{
        GetInset=function() return inset end,
        GetChildExtentPadding=function() return padding end,
        Generate=function(self)
            local t=self:AttachTexture()
            t:SetAtlas("common-dropdown-bg")
            t:SetPoint("TOPLEFT",-10,3)
            t:SetPoint("BOTTOMRIGHT",10,-3)
            t:SetAlpha(.925)
        end,
    })
end
bind("WowStyle1DropdownMixin",dropdown)
