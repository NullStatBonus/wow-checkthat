-- SharedXML vectors, UI panel templates and frame callbacks.
local st,installed,era=...
local function bind(name,methods)
    local t=_G
    if name then t=rawget(_G,name) end
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_panelhelpers.lua"
            installed[#installed+1]=path
        end
    end
end
local v,api={},{}
function v:SetXYZW(x,y,z,w) self.x,self.y,self.z,self.w=x,y,z,w end
function v:GetXYZW() return self.x,self.y,self.z,self.w end
function v:OnLoad(...) self:SetXYZW(...) end
function v:IsEqualTo(b) return self.x==b.x and self.y==b.y and self.z==b.z and self.w==b.w end
function api.CreateVector4D(...)
    local result=CreateFromMixins(Vector4DMixin)
    result:OnLoad(...)
    return result
end
function v:Clone() return api.CreateVector4D(self:GetXYZW()) end
function api.AreVector4DEqual(a,b)
    if a and b then return a:IsEqualTo(b) end
    return a==b
end
function api.Vector4D_Add(x,y,z,w,a,b,c,d) return x+a,y+b,z+c,w+d end
function api.Vector4D_Subtract(x,y,z,w,a,b,c,d) return x-a,y-b,z-c,w-d end
function api.Vector4D_Dot(x,y,z,w,a,b,c,d) return x*a+y*b+z*c+w*d end
function api.Vector4D_ScaleBy(s,x,y,z,w) return s*x,s*y,s*z,s*w end
function api.Vector4D_DivideBy(s,x,y,z,w) return x/s,y/s,z/s,w/s end
function api.Vector4D_GetLengthSquared(x,y,z,w) return x*x+y*y+z*z+w*w end
function api.Vector4D_GetLength(...) return math.sqrt(api.Vector4D_GetLengthSquared(...)) end
function api.Vector4D_Normalize(...) return api.Vector4D_DivideBy(api.Vector4D_GetLength(...),...) end
function v:GetLengthSquared() return api.Vector4D_GetLengthSquared(self:GetXYZW()) end
function v:GetLength() return api.Vector4D_GetLength(self:GetXYZW()) end
function v:Dot(b) return api.Vector4D_Dot(self.x,self.y,self.z,self.w,b:GetXYZW()) end
function v:Normalize() self:SetXYZW(api.Vector4D_Normalize(self:GetXYZW())); return self end
function v:Add(b) self:SetXYZW(api.Vector4D_Add(self.x,self.y,self.z,self.w,b:GetXYZW())); return self end
function v:Subtract(b) self:SetXYZW(api.Vector4D_Subtract(self.x,self.y,self.z,self.w,b:GetXYZW())); return self end
function v:ScaleBy(s) self:SetXYZW(api.Vector4D_ScaleBy(s,self:GetXYZW())); return self end
function v:DivideBy(s) self:SetXYZW(api.Vector4D_DivideBy(s,self:GetXYZW())); return self end
function api.Vector4D_AddVector(a,b) return a:Clone():Add(b) end
function api.Vector4D_SubtractVector(a,b) return a:Clone():Subtract(b) end
function api.Vector4D_NormalizeVector(a) return a:Clone():Normalize() end
function api.Vector4D_ScaleVector(s,a) return a:Clone():ScaleBy(s) end
bind("Vector4DMixin",v)

function api.BagSearch_OnChar(box)
    if box:GetText():match("(.)%1%1%1$") then box:ClearFocus() end
end
function api.BeginActionBarTransition(bar,entering)
    bar:Show()
    bar.hideOnFinish=not entering
    bar.slideOut:Play(entering)
end
function api.ActionBarBusy() return OverrideActionBar.slideOut:IsPlaying() or C_PetBattles.IsInBattle() end
if era then
    function api.TradeSkillFrameIncrement_OnClick()
        local count=TradeSkillInputBox:GetNumber()
        if count<100 then TradeSkillInputBox:SetNumber(count+1) end
    end
    function api.TradeSkillFrameDecrement_OnClick()
        local count=TradeSkillInputBox:GetNumber()
        if count>0 then TradeSkillInputBox:SetNumber(count-1) end
    end
end
bind(nil,api)
if era then return end

bind("PVPMatchUtil",{GetColorIndex=function(team,alternate) return team*2+(alternate and 2 or 1) end})
bind("ColorPickerFrameMixin",{
    GetPreviousValues=function(self) local t=self.previousValues; return t.r,t.g,t.b,t.a end,
    GetExtraInfo=function(self) return self.extraInfo end,
    GetColorRGB=function(self) return self.Content.ColorPicker:GetColorRGB() end,
    GetColorAlpha=function(self) return self.Content.ColorPicker:GetColorAlpha() end,
})
bind("PlayerChoiceBaseOptionButtonTemplateMixin",{OnConfirm=function(self)
    C_PlayerChoice.SendPlayerChoiceResponse(self.buttonID)
    if self.parentOption then self.parentOption:OnSelected() end
end})

local narration={}
function narration.ResolveForwardedRegion(r)
    while r and r.NarrationGetForwardedRegion do r=r:NarrationGetForwardedRegion() end
    return r
end
function narration.CreateNarrationInfo(name,trigger,context,description,index)
    return {name=name,triggerType=trigger,context=context,description=description,indexInfo=index}
end
function narration.MakeNarrationString(...)
    local parts={}
    for i=1,select("#",...) do
        local part=select(i,...)
        if part and part~="" then parts[#parts+1]=part end
    end
    if #parts>0 then return table.concat(parts,NARRATION_SEPARATOR) end
    return nil
end
function narration.MakeNarrationStringFromIndexInfo(info)
    if info and info.index and info.total and info.total>1 then
        return NARRATION_INDEX_INFO_FORMAT:format(info.index,info.total)
    end
    return nil
end
function narration.MakeNarrationStringFromInfo(info)
    return narration.MakeNarrationString(info.name,info.context,info.description,narration.MakeNarrationStringFromIndexInfo(info.indexInfo))
end
function narration.GetCheckboxContext(box)
    local fmt=NARRATION_STATUS_DISABLED_FORMAT
    if box:IsEnabled() then fmt=box:GetChecked() and NARRATION_STATUS_CHECKED_FORMAT or NARRATION_STATUS_UNCHECKED_FORMAT end
    return fmt:format(NARRATION_OBJECT_CHECKBOX)
end
function narration.ShouldRegionNavigationSkipTooltips(r)
    if not r or not r.NarrationNavigationShouldSkipTooltips then return false end
    return r:NarrationNavigationShouldSkipTooltips()
end
for _,kind in ipairs({"Name","Description"}) do
    local key="narration"..kind
    local get,set="NarrationGet"..kind,"SetNarration"..kind
    local name="NarrationStatic"..kind.."Mixin"
    bind(name,{[get]=function(self) return self[key] end,[set]=function(self,value) self[key]=value end})
    bind("NarrationForward"..kind.."ToParentMixin",{[get]=function(self)
        local parent=self:GetParent()
        return parent[get](parent)
    end})
    narration["SetStatic"..kind]=function(r,value)
        Mixin(r,_G[name])
        r[set](r,value)
    end
end
bind("NarrationForwardToParentMixin",{NarrationGetForwardedRegion=function(self) return self:GetParent() end})
bind("NarrationUtil",narration)

local function text(region)
    local value=region and region:GetText()
    if value and value~="" then return value end
    return nil
end
local function label(r) return r.narrationLabel or text(r.narrationLabelRegion) end
local function boxLabel(r) return label(r) or text(r.Label) end
local function instructions(r) return text(r.Instructions) or r.instructionText end
local function current(r)
    local value=text(r)
    if value and r.narrationHideText then return NARRATION_STATUS_HIDDEN end
    return value
end
local function fieldContext(kind)
    return function(r)
        if r:IsEnabled() then return kind end
        return NARRATION_STATUS_DISABLED_FORMAT:format(kind)
    end
end
local function setLabel(r,region) r.narrationLabelRegion=region end
bind("NarrationEditBoxMixin",{
    SetNarrationLabelRegion=setLabel,
    NarrationGetName=function(r) return boxLabel(r) or instructions(r) end,
    NarrationGetDescription=current,
    NarrationGetContext=fieldContext(NARRATION_OBJECT_EDIT_FIELD),
})
bind("NarrationSearchBoxMixin",{
    NarrationGetName=function(r) return boxLabel(r) or current(r) or instructions(r) end,
    NarrationGetDescription=function(r)
        if boxLabel(r) then return current(r) or instructions(r) end
        return nil
    end,
    NarrationGetContext=fieldContext(NARRATION_OBJECT_SEARCH_FIELD),
})
bind("NarrationSliderMixin",{
    SetNarrationLabelRegion=setLabel,
    SetNarrationValueFormatter=function(r,fn) r.narrationValueFormatter=fn end,
    NarrationGetContext=fieldContext(NARRATION_OBJECT_SLIDER),
    NarrationGetName=label,
    NarrationGetDescription=function(r)
        local value=r:GetValue()
        local fmt=r.narrationValueFormatter
        return fmt and fmt(value,r:GetMinMaxValues()) or tostring(value)
    end,
})
bind("NarrationHTMLMixin",{NarrationGetName=function(r)
    local data=r:GetTextData()
    if not data or #data==0 then return nil end
    local parts={}
    for _,node in ipairs(data) do parts[#parts+1]=node.text end
    return table.concat(parts," ")
end})
