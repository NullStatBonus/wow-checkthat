-- Blizzard_QuestNavigation/SuperTrackedFrame.lua and SuperTrackedFrame.xml.
local st,installed,era=...
if era or not rawget(_G,"SuperTrackedFrameMixin") then return end

-- Blizzard disabled the flash. Keep the hook callable with zero return values.
local path="SuperTrackedFrameMixin.PingNavFrame"
if st.generated[path] and SuperTrackedFrameMixin.PingNavFrame==st.generated[path] then
    function SuperTrackedFrameMixin:PingNavFrame() end
    installed[#installed+1]=path
    st.generated[path],st.installedFrom[path]=nil,"fake_supertracked.lua"
end
st.clientHooks=st.clientHooks or {}
st.clientHooks[path]=true

function st.setupSuperTrackedFrame(f)
    Mixin(f,SuperTrackedFrameMixin)
    f:SetFrameStrata("BACKGROUND")
    f:SetSize(100,100)
    -- The census names these fields without a type, so detach the placeholder frames.
    for _,key in ipairs({"Icon","Arrow","DistanceText","IconBorder"}) do
        if f[key] then f[key]:SetParent(nil) end
    end
    f.Icon=f:CreateTexture(nil,"BACKGROUND")
    f.Arrow=f:CreateTexture(nil,"BACKGROUND")
    f.DistanceText=f:CreateFontString(nil,"BACKGROUND","GameFontNormal")
    f.DistanceText:SetFontObject(GameFontNormal)
    f.IconBorder=f:CreateTexture(nil,"OVERLAY")
    f.Icon:SetAtlas("Navigation-Tracked-Icon",true)
    f.Icon:SetPoint("CENTER",f)
    f.Arrow:SetAtlas("Navigation-Tracked-Arrow",true)
    f.Arrow:SetPoint("CENTER",f,"CENTER",0,60)
    f.Arrow:Hide()
    f.DistanceText:SetJustifyV("TOP")
    f.DistanceText:SetSize(0,20)
    f.DistanceText:SetPoint("TOP",f.Icon,"BOTTOM",0,-8)
    f.IconBorder:SetPoint("TOPLEFT",f.Icon,"TOPLEFT",-12,12)
    f.IconBorder:SetPoint("BOTTOMRIGHT",f.Icon,"BOTTOMRIGHT",12,-12)
    f.IconBorder:Hide()
    f:SetScript("OnEvent",f.OnEvent)
    f:SetScript("OnUpdate",f.OnUpdate)
    f:OnLoad()
end
