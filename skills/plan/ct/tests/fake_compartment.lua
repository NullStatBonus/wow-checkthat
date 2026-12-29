-- The addon compartment of the Forever minimap (Blizzard_Minimap/Mainline/AddonCompartment.lua): TOC entries, RegisterAddon, count and menu.
local st,installed,era=...
local target,frame=rawget(_G,"AddonCompartmentMixin"),rawget(_G,"AddonCompartmentFrame")
if era or not (target and frame and st.setupDropdownButton) then return end
local M={}
function M:UpdateDisplay()
    local count=#self.registeredAddons
    if self.Text then self.Text:SetText(count) end
    local off=C_GameRules.IsGameRuleActive(Enum.GameRule.UserAddonsDisabled) and not IsTestBuild()
    self:SetShown(count>0 and not off)
end
function M:RegisterAddon(entry)
    self.registeredAddons[#self.registeredAddons+1]=entry
    self:UpdateDisplay()
end
-- An entry that a TOC names calls a global function of the addon, by name, with the addon's name first and as insecure code.
function M:RegisterAddons()
    local player=UnitGUID("player")
    for i=1,C_AddOns.GetNumAddOns() do
        local name,title,_,loadable,reason=C_AddOns.GetAddOnInfo(i)
        local function field(key) return C_AddOns.GetAddOnMetadata(i,key) end
        local onDemand=reason=="DEMAND_LOADED"
        local function caller(global,convert)
            return global and function(...)
                if onDemand and not C_AddOns.IsAddOnLoaded(name) then C_AddOns.LoadAddOn(name) end
                if select(6,C_AddOns.GetAddOnInfo(name))~="SECURE" then forceinsecure() end
                _G[global](name,convert(...))
            end or nil
        end
        local click=field("AddonCompartmentFunc")
        if click and (loadable or onDemand) and C_AddOns.GetAddOnEnableState(i,player)==Enum.AddOnEnableState.All then
            local function same(button) return button end
            self.registeredAddons[#self.registeredAddons+1]={
                text=title,icon=field("IconTexture") or field("IconAtlas"),
                func=caller(click,function(_,input) return input and input.buttonName end),
                funcOnEnter=caller(field("AddonCompartmentFuncOnEnter"),same),
                funcOnLeave=caller(field("AddonCompartmentFuncOnLeave"),same),
            }
        end
    end
    self:UpdateDisplay()
end
function M:OnEvent(event)
    if event~="PLAYER_ENTERING_WORLD" then return end
    self:RegisterAddons()
    self:UnregisterEvent(event)
end
for key,fn in pairs(M) do
    local path="AddonCompartmentMixin."..key
    if st.generated[path] and target[key]==st.generated[path] then
        target[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_compartment.lua"
        installed[#installed+1]=path
    end
    frame[key]=target[key]
end
for key,fn in pairs(DropdownButtonMixin) do if not M[key] then frame[key]=fn end end
st.setupDropdownButton(frame)
frame.registeredAddons={}
frame:SetupMenu(function(_,root)
    root:SetTag("MENU_ADDON_COMPARTMENT")
    table.sort(frame.registeredAddons,function(a,b) return strcmputf8i(C_StringUtil.StripHyperlinks(a.text),C_StringUtil.StripHyperlinks(b.text))<0 end)
    for _,entry in ipairs(frame.registeredAddons) do
        local button=root:CreateButton(entry.text,entry.func)
        button:AddInitializer(function(row)
            row:RegisterForClicks("AnyUp")
            local icon,text=row:AttachTexture(),row.fontString
            icon:SetPoint(entry.icon and "RIGHT" or "LEFT")
            if entry.icon then
                icon:SetSize(16,16)
                if C_Texture.GetAtlasInfo(entry.icon) then icon:SetAtlas(entry.icon) else icon:SetTexture(entry.icon) end
            end
            icon:SetShown(entry.icon~=nil)
            text:ClearAllPoints()
            text:SetPoint("LEFT")
            text:SetTextToFit(entry.text)
            text:SetWidth(text:GetWidth()+(entry.icon and 16 or 0))
        end)
        button:SetOnEnter(entry.funcOnEnter)
        button:SetOnLeave(entry.funcOnLeave)
    end
end)
frame:Hide()
frame:SetScript("OnEvent",frame.OnEvent)
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
