-- SharedXML/Shared/Frame/Event*.lua and matching intrinsic XML.
local st,installed=...
local registry=rawget(_G,"CallbackRegistryMixin")
if not registry then return end
local function install(name,key,fn)
    local mixin=_G[name]
    local path=name.."."..key
    if st.generated[path] and mixin[key]==st.generated[path] then
        mixin[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_eventframe.lua"
        installed[#installed+1]=path
    end
end
local handlers={
    EventFrame={"OnHide","OnShow","OnSizeChanged"},
    EventScrollFrame={"OnHorizontalScroll","OnVerticalScroll","OnScrollRangeChanged","OnMouseWheel","OnSizeChanged"},
    EventButton={"OnMouseUp","OnMouseDown","OnClick","OnEnter","OnLeave","OnSizeChanged"},
    EventEditBox={"OnMouseDown","OnMouseUp","OnTabPressed","OnTextChanged","OnCursorChanged","OnEscapePressed",
        "OnEnterPressed","OnKeyDown","OnEditFocusGained","OnEditFocusLost"},
}
local templates={}
st.frames.eventTypes=templates
for kind,names in pairs(handlers) do
    local name=kind.."Mixin"
    local mixin=rawget(_G,name)
    if mixin then
        for key,fn in pairs(registry) do
            if type(fn)=="function" and st.installedFrom["CallbackRegistryMixin."..key]=="fake_blizzard.lua" then
                install(name,key,fn)
            end
        end
        mixin.Event=mixin.Event or {}
        local scripts={{handler="OnLoad",method="OnLoad_Intrinsic"}}
        local frame=kind=="EventFrame" or kind=="EventScrollFrame"
        if frame then install(name,"OnLoad_Intrinsic",function(self) registry.OnLoad(self) end) end
        for _,event in ipairs(names) do
            mixin.Event[event]=event
            local key=event.."_Intrinsic"
            local pre=kind=="EventScrollFrame" and event~="OnSizeChanged"
            scripts[#scripts+1]={handler=event,method=key,intrinsicOrder=pre and "precall" or "postcall"}
            if frame then
                local fn
                if event=="OnHide" or event=="OnShow" then
                    fn=function(self) self:TriggerEvent(event) end
                elseif event=="OnSizeChanged" or event=="OnScrollRangeChanged" then
                    fn=function(self,x,y) self:TriggerEvent(event,x,y) end
                else
                    fn=function(self,n) self:TriggerEvent(event,n) end
                end
                install(name,key,fn)
            end
        end
        templates[kind]={name=kind,type=kind:sub(6),mixin={name},scripts=scripts,intrinsic=true}
    end
end
