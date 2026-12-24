-- Blizzard_FrameEffects/EffectFactory.lua and GlowEmitter.lua.
local st,installed,era=...
local function install(target,path,key,fn,previous)
    if target and st.generated[path] and (previous or target)[key]==st.generated[path] then
        installed[#installed+1]=path
        target[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_glowemitter.lua"
    end
end
local function bind(name,methods)
    for k,v in pairs(methods) do install(rawget(_G,name),name.."."..k,k,v) end
end
local function api(name,fn) install(_G,name,name,fn) end
local effect,glow={},{}
function effect:Init(kind,template) self.pool=CreateFramePool(kind,nil,template) end
function effect:Attach(frame,target,x,y,w,h)
    frame:SetParent(target)
    frame:SetFrameStrata(frame:GetFrameStrata())
    frame:ClearAllPoints()
    frame.originalWidth=frame.originalWidth or frame:GetWidth()
    frame.originalHeight=frame.originalHeight or frame:GetHeight()
    frame:SetWidth(w or frame.originalWidth)
    frame:SetHeight(h or frame.originalHeight)
end
function effect:GetExisting(target)
    for frame in self.pool:EnumerateActive() do if frame.target==target then return frame end end
end
function effect:HasExisting(target) return self:GetExisting(target)~=nil end
function effect:Show(target,anim,x,y,w,h)
    assert(anim~=nil,"EffectFactory missing animEnum")
    if self:HasExisting(target) then return end
    local frame=self.pool:Acquire()
    frame.target=target
    self:Attach(frame,target,x,y,w,h)
    frame:Show()
    frame:Play(anim)
end
function effect:Hide(target)
    local frame=self:GetExisting(target)
    if not frame then return end
    frame:StopAnimating()
    self.pool:Release(frame)
end
function effect:SetShown(show,target,...)
    if show then self:Show(target,...) else self:Hide(target) end
end
function glow:OnLoad()
    -- GlowEmitterTemplate has a 1x1 base size and four looping groups.
    if self:GetWidth()==0 and self:GetHeight()==0 then self:SetSize(1,1) end
    self.anims={}
    for key,id in pairs(GlowEmitterMixin.Anims) do
        self.anims[id]=self[key]
        self[key]:SetLooping("REPEAT")
    end
    self.NineSlice:SetBorderBlendMode("ADD")
end
function glow:Play(anim)
    local group=self.anims[anim]
    assert(group,string.format("Missing an animation for animType %d",anim))
    group:Play()
end
bind("EffectFactoryMixin",effect)
bind("GlowEmitterMixin",glow)
bind("GlowEmitterFactory",{Attach=function(self,frame,target,x,y,w,h)
    EffectFactoryMixin.Attach(self,frame,target,x,y,w,h)
    if w then frame:SetPoint("CENTER")
    else
        frame:SetPoint("LEFT",target,-(x or 12),y or 0)
        frame:SetPoint("RIGHT",target,x or 12,y or 0)
    end
end})
bind("GlowEmitterFactory",effect)
local factory=rawget(_G,"GlowEmitterFactory")
if factory and st.installedFrom["GlowEmitterFactory.Init"]=="fake_glowemitter.lua" then
    local old=factory.pool
    factory:Init("Frame","GlowEmitterTemplate")
    if old then
        local pool=factory.pool
        -- A pool from the UI source is itself a proxy: its own private closure is all that keeps the pool behind it alive.
        local private=rawget(pool,"private")
        if not private then
            local proxy={}
            ProxyUtil.SetPrivateReference(proxy,pool)
            private=proxy.private
        end
        install(pool,"GlowEmitterFactory.pool.private","private",private,old)
        install(pool,"GlowEmitterFactory.pool.GetTemplate","GetTemplate",pool.GetTemplate,old)
    end
end

-- Blizzard_UIPanelTemplates/{Classic,Mainline}/AutoCastTemplates.lua.
local overlay={}
if era then
    local manager={}
    function manager:OnLoad()
        self.autocastShineSpeeds={2,4,6,8}
        self.autocastShineTimers={0,0,0,0}
        self.activeShines={}
    end
    function manager:AddActiveShine(b)
        for _,active in ipairs(self.activeShines) do if b==active then return end end
        table.insert(self.activeShines,b)
    end
    function manager:RemoveActiveShine(b)
        for i,active in ipairs(self.activeShines) do if b==active then table.remove(self.activeShines,i); return end end
    end
    local edges={{"TOPLEFT",1,0},{"TOPRIGHT",0,-1},{"BOTTOMRIGHT",-1,0},{"BOTTOMLEFT",0,1}}
    local starts={0,2,1,3}
    function manager:OnUpdate(dt)
        if #self.activeShines==0 then return end
        for i,speed in ipairs(self.autocastShineSpeeds) do
            local time=self.autocastShineTimers[i]+dt
            if time>speed*4 then time=time-speed*4 end
            self.autocastShineTimers[i]=time
            local phase=math.min(3,math.max(0,math.ceil(time/speed)-1))
            for _,b in ipairs(self.activeShines) do
                local offset=(time-speed*phase)/speed*b:GetWidth()
                for j,start in ipairs(starts) do
                    local edge=edges[(start+phase)%4+1]
                    b.sparkles[(j-1)*4+i]:SetPoint("CENTER",b,edge[1],edge[2]*offset,edge[3]*offset)
                end
            end
        end
    end
    function overlay:OnLoad()
        for _,tex in ipairs(self.sparkles) do tex:SetVertexColor(AUTOCAST_SHINE_R,AUTOCAST_SHINE_G,AUTOCAST_SHINE_B) end
    end
    function overlay:ShowAutoCastEnabled(enabled)
        if enabled then AutoCastOverlayManager:AddActiveShine(self) else AutoCastOverlayManager:RemoveActiveShine(self) end
        for _,tex in ipairs(self.sparkles) do tex:SetShown(enabled) end
    end
    bind("AutoCastOverlayManagerMixin",manager)
    if AutoCastOverlayManager and AutoCastOverlayManagerMixin then
        local m=Mixin(AutoCastOverlayManager,AutoCastOverlayManagerMixin)
        m:OnLoad()
        m:SetScript("OnUpdate",m.OnUpdate)
    end
else
    function overlay:ShowAutoCastEnabled(enabled)
        self.autoCastEnabled=enabled
        self:UpdateShineAnim()
    end
    function overlay:OnShow() self:UpdateShineAnim() end
    overlay.OnHide=overlay.OnShow
    function overlay:UpdateShineAnim()
        local active=self.autoCastEnabled and self:IsShown()
        local anim=self.Shine.Anim
        if active and not anim:IsPlaying() then anim:Play()
        elseif not active and anim:IsPlaying() then anim:Stop() end
        self.Shine:SetShown(active)
    end
end
bind("AutoCastOverlayMixin",overlay)

-- SharedXMLBase/TextureUtil.lua and DirtiableMixin.
local function address(mode)
    if mode==TextureKitConstants.AddressModeWrap then return "REPEAT",true end
    if mode~=TextureKitConstants.AddressModeAllowAssetToDetermine then return "CLAMP",false end
end
api("SetTextureWithAddressModeOptions",function(tex,asset,size,u,v,reset)
    local h,ht=address(u)
    local vert,vt=address(v)
    if era then reset=nil end
    if not CheckSetAtlas(tex,asset,size,nil,reset,h,vert) then tex:SetTexture(asset,h,vert,nil) end
    if ht~=nil then tex:SetHorizTile(ht) end
    if vt~=nil then tex:SetVertTile(vt) end
end)
local dirty={}
function dirty:SetDirtyMethod(fn)
    self.dirtyCallback=function() fn(self); self.dirty=nil end
end
function dirty:MarkDirty()
    if not self.dirty then RunNextFrame(self.dirtyCallback) end
    self.dirty=true
end
bind("DirtiableMixin",dirty)
if era then return end

-- SharedXML/MarchingAnts.lua. Only the named anchor offsets are used here.
-- The client SetInset* functions access an unbound self in SetInsetsInternal.
local ants={}
function ants:OnLoad() self:SetDirtyMethod(self.Clean); self:SetupAssets() end
function ants:OnShow()
    self:RegisterEvent("UI_SCALE_CHANGED")
    self:RegisterEvent("DISPLAY_SIZE_CHANGED")
    self:CheckResumePlaying()
end
function ants:OnHide()
    self:UnregisterEvent("UI_SCALE_CHANGED")
    self:UnregisterEvent("DISPLAY_SIZE_CHANGED")
    self:Stop()
end
function ants:OnEvent() self:MarkDirty() end
function ants:Clean() self:Stop(); self:SetupAssets(); self:CheckResumePlaying() end
function ants:CheckResumePlaying() if self:IsVisible() and self:GetSpeed()>0 then self:Play() end end
function ants:Play() self.MarchingAnim:Play() end
function ants:Pause() self.MarchingAnim:Pause() end
function ants:Stop() self.MarchingAnim:Stop() end
function ants:GetSpeed() return self.animSpeed or 1 end
function ants:SetSpeed(value)
    self.animSpeed=math.max(value or 1,0)
    if self.animSpeed==0 then self:Pause()
    else self.MarchingAnim:SetAnimationSpeedMultiplier(self.animSpeed); self:CheckResumePlaying() end
end
function ants:GetHorizontalAsset() return self.horizontalAsset or "UI-RaidFrames-SingleAnt-Horiz" end
function ants:GetVerticalAsset() return self.verticalAsset or "UI-RaidFrames-SingleAnt-Vertical" end
function ants:GetCornersAsset() return self.cornersAsset end
function ants:SetHorizontalAsset(asset) self.horizontalAsset=asset; self:MarkDirty() end
function ants:SetVerticalAsset(asset) self.verticalAsset=asset; self:MarkDirty() end
function ants:SetCornersAsset(asset) self.cornersAsset=asset; self:MarkDirty() end
local anchors={
    Top={"TOPLEFT","TOPRIGHT","topOffsetP"},Bottom={"BOTTOMLEFT","BOTTOMRIGHT","bottomOffsetP"},
    Left={"TOPLEFT","BOTTOMLEFT","leftOffsetP"},Right={"TOPRIGHT","BOTTOMRIGHT","rightOffsetP"},
    Corners={"TOPLEFT","BOTTOMRIGHT","cornerOffsetP"},
}
local function setup(f,key,asset,horizontal)
    local tex,p=f[key],anchors[key]
    if key=="Corners" then tex:SetAtlas(asset)
    else
        local k=TextureKitConstants
        local wrap,clamp=k.AddressModeWrap,k.AddressModeClamp
        SetTextureWithAddressModeOptions(tex,asset,k.UseAtlasSize,horizontal and wrap or clamp,horizontal and clamp or wrap,true)
    end
    tex:ClearAllPoints()
    for i=1,2 do tex:SetPoint(p[i],f,p[i],f[p[3]..i.."X"] or 0,f[p[3]..i.."Y"] or 0) end
end
function ants:SetupAssets()
    setup(self,"Top",self:GetHorizontalAsset(),true)
    setup(self,"Bottom",self:GetHorizontalAsset(),true)
    setup(self,"Left",self:GetVerticalAsset(),false)
    setup(self,"Right",self:GetVerticalAsset(),false)
    local corners=self:GetCornersAsset()
    if corners then setup(self,"Corners",corners); self.Corners:Show() else self.Corners:Hide() end
end
function ants:SetColor(color)
    for key in pairs(anchors) do self[key]:SetVertexColor(color:GetRGBA()) end
end
function ants:SetGradient(orientation,start,finish)
    self.Corners:SetGradient(orientation,finish,start)
    if orientation=="HORIZONTAL" then
        self.Top:SetGradient(orientation,start,finish)
        self.Bottom:SetGradient(orientation,start,finish)
        self.Left:SetVertexColor(start:GetRGBA())
        self.Right:SetVertexColor(finish:GetRGBA())
    else
        self.Left:SetGradient(orientation,finish,start)
        self.Right:SetGradient(orientation,finish,start)
        self.Top:SetVertexColor(start:GetRGBA())
        self.Bottom:SetVertexColor(finish:GetRGBA())
    end
end
function ants:SetLineThickness(w,h)
    self.Left:SetWidth(w)
    self.Right:SetWidth(w)
    self.Top:SetHeight(h)
    self.Bottom:SetHeight(h)
end
function ants:AnchorAroundTarget(target,h,v)
    if not target then return end
    h,v=h or 0,v or 0
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT",target,"TOPLEFT",-h,v)
    self:SetPoint("BOTTOMRIGHT",target,"BOTTOMRIGHT",h,-v)
end
bind("MarchingAntsMixin",dirty)
bind("MarchingAntsMixin",ants)
api("MarchingAnts_CreateAsChildOf",function(parent,template,key)
    key=key or "MarchingAnts"
    if parent and parent[key] then return parent[key] end
    local f=CreateFrame("Frame",nil,parent,template or "MarchingAntsTemplate")
    if parent then f:SetParentKey(key) end
    return f
end)
api("MarchingAnts_Create",function(parent,w,h,template,anchor,key)
    local f=MarchingAnts_CreateAsChildOf(parent,template,key)
    if w and h then f:SetSize(w,h) end
    if anchor then anchor:SetPoint(f,true) end
    return f
end)
api("MarchingAnts_CreateForTarget",function(target,template,h,v,key)
    local f=MarchingAnts_CreateAsChildOf(target,template,key)
    f:AnchorAroundTarget(target,h,v)
    return f
end)
