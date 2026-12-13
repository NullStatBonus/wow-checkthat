-- Blizzard_SharedXML/Shared/Frame/EventButton.lua and DropDownToggleButton.lua.
local st,installed,era=...
local function bind(name,key,fn,sound)
    local t,path=_G[name],name.."."..key
    if st.generated[path] and t[key]==st.generated[path] then
        installed[#installed+1]=path
    -- Era's isolated sound helper misses the active client's PlaySound.
    elseif not (era and sound and st.installedFrom[path]=="blizzard-ui") then return end
    t[key]=fn
    st.generated[path],st.installedFrom[path]=nil,"fake_eventbutton.lua"
end
bind("EventButtonMixin","OnLoad_Intrinsic",function(self)
    CallbackRegistryMixin.OnLoad(self)
end)
local function event(key,arity,requiresEnabled,sound)
    bind("EventButtonMixin",key.."_Intrinsic",function(self,a,b)
        if requiresEnabled and not self:IsEnabled() then return end
        if arity==0 then self:TriggerEvent(key)
        elseif arity==1 then self:TriggerEvent(key,a)
        else self:TriggerEvent(key,a,b) end
        -- The callback can disable the button or replace the sound.
        local id=sound and self[sound]
        if id and self:IsEnabled() then PlaySound(id) end
    end,sound)
end
event("OnMouseDown",1,true,"mouseDownSoundKitID")
event("OnMouseUp",2,false,"mouseUpSoundKitID")
event("OnClick",2,true,"clickSoundKitID")
event("OnEnter",0,true)
event("OnLeave",0,false)
event("OnSizeChanged",2,false)

bind("DropDownToggleButtonMixin","OnLoad_Intrinsic",function(self)
    self:RegisterForMouse("LeftButtonDown","LeftButtonUp")
end)
bind("DropDownToggleButtonMixin","HandlesGlobalMouseEvent",function(_,button,event)
    return event=="GLOBAL_MOUSE_DOWN" and button=="LeftButton"
end)
