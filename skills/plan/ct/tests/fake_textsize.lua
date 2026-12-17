-- Blizzard_AccessibilityTemplates/TextSizeManager{,Game}.lua, FontDocumentation.lua.
local st,installed,era=...
local g=_G
local function bind(name,target,key,fn)
    local path=name and name.."."..key or key
    if st.generated[path] and st.generated[path]==target[key] then
        target[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_textsize.lua"
        installed[#installed+1]=path
    end
end

-- Fixtures opt into scaling. A plain CreateFont has no stock XML metadata.
bind(nil,g,"GetFontInfo",function(font)
    if type(font)=="string" then font=rawget(g,font) end
    if type(font)~="table" or not font.GetObjectType or font:GetObjectType()~="Font" then return end
    local _,height,flags=font:GetFont()
    local x,y=font:GetShadowOffset()
    local shadow=g.CreateColor(font:GetShadowColor())
    return {height=height,fontObject=font,canBeUserScaled=font.canBeUserScaled==true,
        outline=flags:match("THICKOUTLINE") or flags:match("OUTLINE") or "",
        color=g.CreateColor(font:GetTextColor()),
        shadow=select(4,shadow:GetRGBA())>0 and {x=x,y=y,color=shadow} or nil}
end)

local game,base=rawget(g,"TextSizeManager"),rawget(g,"TextSizeManagerBase")
if not game or not base then return end
local m={}
local function read(self)
    if era then return self:GetCVarName() end
    return self:GetReadCVarName()
end
if era then
    function m:SetCVarName(name) self.cvarName=name end
    function m:GetCVarName() return self.cvarName end
    function m:SetSettingValue(value) g.SetCVar(self:GetCVarName(),value) end
else
    function m:SetCVarNames(...) self.cvarNames={...} end
    function m:GetCVarNames() return self.cvarNames end
    function m:GetReadCVarName() return self:GetCVarNames()[1] end
    function m:GetSettingDefaultValue() return tonumber(g.GetCVarDefault(self:GetReadCVarName())) end
    function m:SetSettingValue(value)
        for _,key in pairs(self:GetCVarNames()) do g.SetCVar(key,value) end
    end
end
function m:GetSettingValue() return g.GetCVarNumberOrDefault(read(self)) end
function m:SetMinimumScale(scale) self.minScale=math.max(0.5,scale or 0) end
function m:GetMinimumScale() return self.minScale end
function m:GetScale(scale) return math.max(scale or self:GetSettingValue(),self:GetMinimumScale()) end
function m:GetDefaultScaleWeight() return self.defaultScaleWeight end
function m:GetWeightedScale(scale,info)
    local weight=info and info.useScaleWeight and (info.scaleWeight or self:GetDefaultScaleWeight()) or 1
    return 1+(scale-1)*weight
end
function m:GetScaledValue(value) return value*self:GetScale() end
function m:GetScaledValueWeighted(value,info) return value*self:GetWeightedScale(self:GetScale(),info) end
function m:RegisterObject(obj,info)
    self.registeredObjects[obj]=info or obj
    if not era then self:UpdateObject(obj) end
end
function m:UpdateObject(obj) obj:OnTextScaleUpdated(self:GetScale(),self.registeredObjects[obj]) end
function m:UpdateRegisteredObjects(scale)
    for obj,info in pairs(self.registeredObjects) do obj:OnTextScaleUpdated(scale,info) end
end
function m:UpdateRegisteredSystems(scale) g.EventRegistry:TriggerEvent("TextSizeManager.OnTextScaleUpdated",scale) end
function m:BuildFonts()
    self.fonts={}
    for _,name in ipairs(g.GetFonts()) do
        local info=g.GetFontInfo(name)
        if info and info.canBeUserScaled then
            self.fonts[name]={info=info,baseHeight=info.height,object=info.fontObject}
        end
    end
end
function m:GetFonts() return self.fonts end
function m:GetFontBaseHeight(name)
    local fonts=self:GetFonts()
    return fonts and fonts[name] and fonts[name].baseHeight or 0
end
function m:GetResizedFontHeight(name,scale) return self:GetFontBaseHeight(name)*scale end
function m:SetTextScale(scale)
    scale=self:GetScale(scale)
    for _,font in pairs(self.fonts) do font.object:SetFontHeight(scale*font.baseHeight) end
    self:UpdateRegisteredObjects(scale)
    self:UpdateRegisteredSystems(scale)
end
function m:UpdateFonts(value) self:SetTextScale(value) end
function m:Init()
    self.registeredObjects,self.defaultScaleWeight={},0.5
    if era then self:SetCVarName("userFontScale")
    else self:SetCVarNames("userFontScale","userFontScaleGlue") end
    self:SetMinimumScale(0.8)
    self:BuildFonts()
    -- The census CVarCallbackRegistry does not deliver updates.
    local key=read(self)
    g.EventRegistry:RegisterFrameEventAndCallback("CVAR_UPDATE",function(_,name,value)
        if name==key then self:UpdateFonts(value) end
    end,self)
    g.EventUtil.ContinueAfterAllEvents(function() self:UpdateFonts() end,self:GetInitialUpdateEvents())
end
for key,fn in pairs(m) do
    bind("TextSizeManagerBase",base,key,fn)
    bind("TextSizeManager",game,key,fn)
end
bind("TextSizeManager",game,"GetInitialUpdateEvents",function() return "VARIABLES_LOADED" end)
if game.Init==m.Init then game:Init() end
