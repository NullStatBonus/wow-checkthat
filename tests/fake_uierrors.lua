-- Blizzard_UIErrorsFrame, including the Camelot message filter override.
local st,installed,era=...
local target=rawget(_G,"UIErrorsMixin")
if not target then return end
local M,repeatable={},{}
local blocked=era and {} or BLACK_LISTED_MESSAGE_TYPES
blocked[LE_GAME_ERR_SPELL_FAILED_ANOTHER_IN_PROGRESS]=true
for suffix in ([[
    SPELL_FAILED_TOTEMS SPELL_FAILED_EQUIPPED_ITEM SPELL_ALREADY_KNOWN_S
    SPELL_FAILED_SHAPESHIFT_FORM_S SPELL_FAILED_ALREADY_AT_FULL_MANA OUT_OF_MANA
    SPELL_OUT_OF_RANGE SPELL_FAILED_S SPELL_FAILED_REAGENTS SPELL_FAILED_REAGENTS_GENERIC
    SPELL_FAILED_NOTUNSHEATHED SPELL_UNLEARNED_S SPELL_FAILED_EQUIPPED_SPECIFIC_ITEM
    SPELL_FAILED_ALREADY_AT_FULL_POWER_S SPELL_FAILED_EQUIPPED_ITEM_CLASS_S
    SPELL_FAILED_ALREADY_AT_FULL_HEALTH GENERIC_NO_VALID_TARGETS ITEM_COOLDOWN
    CANT_USE_ITEM SPELL_FAILED_ANOTHER_IN_PROGRESS
]]):gmatch("%S+") do
    repeatable[_G["LE_GAME_ERR_"..suffix]]=true
end
if not era then repeatable[LE_GAME_ERR_SPELL_FAILED_CANT_FLY_HERE]=true end
function M:OnLoad()
    for _,event in ipairs({"SYSMSG","UI_INFO_MESSAGE","UI_ERROR_MESSAGE"}) do self:RegisterEvent(event) end
    if not era then FrameUtil.RegisterForTopLevelParentChanged(self) end
    self.flashingFontStrings={}
end
local function add(self,...)
    if era then self:AddMessage(...) else self:CheckAddMessage(...) end
end
function M:OnEvent(event,id,msg,g,b)
    if event=="SYSMSG" then add(self,id,msg,g,b,1)
    elseif event=="UI_INFO_MESSAGE" or event=="UI_ERROR_MESSAGE" then
        local color=event=="UI_INFO_MESSAGE" and YELLOW_FONT_COLOR or RED_FONT_COLOR
        self:TryDisplayMessage(id,msg,color:GetRGB())
    end
end
function M:FlashFontString(font)
    if not GetCVarBool("flashErrorMessageRepeats") then return end
    if not self.flashingFontStrings[font] then
        font.origR,font.origG,font.origB=font:GetTextColor()
        font.origMsg=font:GetText()
    end
    self.flashingFontStrings[font]=GetTime()
    self:SetScript("OnUpdate",self.OnUpdate)
end
function M:OnUpdate()
    local now=GetTime()
    for font,start in pairs(self.flashingFontStrings) do
        local t=now-start
        if font:GetText()~=font.origMsg then self.flashingFontStrings[font]=nil
        else
            local active=font:IsShown() and t<=.2
            local bump=active and 4*math.min(t,.2-t) or 0
            font:SetTextColor(font.origR+bump,font.origG+bump,font.origB+bump)
            if not active then self.flashingFontStrings[font]=nil end
        end
    end
    if not next(self.flashingFontStrings) then self:SetScript("OnUpdate",nil) end
end
function M:TryFlashingExistingMessage(id,msg)
    local font=self:GetFontStringByID(id)
    if not font or font:GetText()~=msg then return false end
    self:FlashFontString(font)
    self:ResetMessageFadeByID(id)
    return true
end
function M:SetMessageTypeEnabled(id,v) if id then blocked[id]=not v end end
function M:ShouldDisplayMessageType(id,msg)
    return not blocked[id] and not (repeatable[id] and self:TryFlashingExistingMessage(id,msg))
end
function M:TryDisplayMessage(id,msg,r,g,b)
    if (not era and self:GetMessagesSuppressed()) or not self:ShouldDisplayMessageType(id,msg) then return end
    self:AddMessage(msg,r,g,b,1,id)
    local _,sound,voice=GetGameMessageInfo(id)
    if voice then C_Sound.PlayVocalErrorSound(voice) elseif sound then PlaySound(sound) end
end
local function external(self,msg,color)
    if self:TryFlashingExistingMessage(LE_GAME_ERR_SYSTEM,msg) then return end
    local r,g,b=color:GetRGB()
    add(self,msg,r,g,b,1,LE_GAME_ERR_SYSTEM)
end
function M:AddExternalErrorMessage(msg) external(self,msg,RED_FONT_COLOR) end
function M:AddExternalWarningMessage(msg) external(self,msg,YELLOW_FONT_COLOR) end
function M:SetMessagesSuppressed(v) self.messagesSuppressed=v end
function M:GetMessagesSuppressed() return self.messagesSuppressed end
function M:SuppressMessagesThisFrame()
    if self:GetMessagesSuppressed() then return end
    self:SetMessagesSuppressed(true)
    C_Timer.After(0,function() self:SetMessagesSuppressed(false) end)
end
function M:CheckAddMessage(...) if not self:GetMessagesSuppressed() then self:AddMessage(...) end end
for k,fn in pairs(M) do
    local path="UIErrorsMixin."..k
    if st.generated[path] and target[k]==st.generated[path] then
        target[k]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_uierrors.lua"
        installed[#installed+1]=path
    end
    if target[k] and UIErrorsFrame then UIErrorsFrame[k]=target[k] end
end
if UIErrorsFrame then
    UIErrorsFrame:SetTimeVisible(2)
    UIErrorsFrame:SetFadeDuration(.5)
    UIErrorsFrame:SetFadePower(3)
    UIErrorsFrame:SetInsertMode("TOP")
    UIErrorsFrame:OnLoad()
    UIErrorsFrame:SetScript("OnEvent",UIErrorsFrame.OnEvent)
end
