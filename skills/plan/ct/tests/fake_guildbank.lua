-- Forever guild bank bootstrap and merchant repair controls.
local st,installed,era=...
if era or not rawget(_G,"GuildBankFrame_LoadUI") then return end
local addon="Blizzard_GuildBankUI"
local api={}
function api.GuildBankFrame_LoadUI()
    if not LoadAddOnWithErrorHandling(addon) then return false end
    if not GuildBankFrame then
        local f=CreateFrame("Frame","GuildBankFrame",UIParent,"BasicFrameTemplate")
        f:Hide()
        UIPanelWindows.GuildBankFrame={area="doublewide",pushable=0,width=793}
        f:SetScript("OnHide",CloseGuildBankFrame)
        f:SetScript("OnShow",function(self)
            self.mode="bank"
            local current=GetCurrentGuildBankTab()
            if not select(3,GetGuildBankTabInfo(current)) then
                for i=1,GetNumGuildBankTabs() do
                    if select(3,GetGuildBankTabInfo(i)) then SetCurrentGuildBankTab(i) break end
                end
            end
            QueryGuildBankTab(GetCurrentGuildBankTab())
        end)
    end
    return true
end
function api.ShowGuildBankFrame()
    if GuildBankFrame_LoadUI() then
        ShowUIPanel(GuildBankFrame)
        if not GuildBankFrame:IsVisible() then CloseGuildBankFrame() end
    end
end
function api.HideGuildBankFrame()
    if C_AddOns.IsAddOnLoaded(addon) and GuildBankFrame then HideUIPanel(GuildBankFrame) end
end
function api.MerchantFrame_UpdateGuildBankRepair()
    local _,can=GetRepairAllCost()
    MerchantGuildBankRepairButton.Icon:SetDesaturated(not can)
    MerchantGuildBankRepairButton:SetEnabled(not not can)
end
for key,fn in pairs(api) do
    if st.generated[key] and _G[key]==st.generated[key] then
        _G[key],st.generated[key],st.installedFrom[key]=fn,nil,"fake_guildbank.lua"
        installed[#installed+1]=key
    end
end
RegisterPlayerInteraction(Enum.PlayerInteractionType.GuildBanker,{frame="GuildBankFrame",
    loadFunc=GuildBankFrame_LoadUI,showFunc=ShowGuildBankFrame,hideFunc=HideGuildBankFrame})
