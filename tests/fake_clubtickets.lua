-- Blizzard_Communities/CommunitiesTicketManagerDialog.lua on Era and Forever.
local st,installed,era=...
if not rawget(_G,"ClubTicketUtil") then return end
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name=="_G" and key or name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_clubtickets.lua"
            installed[#installed+1]=path
        end
    end
end
local events={"CLUB_TICKETS_RECEIVED","CLUB_TICKET_CREATED"}
local uses,durations={1,10,50,100,0},{600,1800,3600,86400,0}
bind("_G",{
    CommunitiesTicketManagerDialog_Open=function(id,stream)
        CommunitiesTicketManagerDialog:SetClubId(id)
        CommunitiesTicketManagerDialog:SetStreamId(stream)
        CommunitiesTicketManagerDialog:Show()
    end,
    CommunitiesTicketManagerDialog_OnStreamChanged=function(id,stream)
        if id==CommunitiesTicketManagerDialog:GetClubId() then CommunitiesTicketManagerDialog:SetStreamId(stream) end
    end,
})
local util={}
function util.GetSecondsRemaining(expires) return expires/1e6-GetServerTime() end
function util.FormatTimeRemaining(expires)
    local seconds=ClubTicketUtil.GetSecondsRemaining(expires)
    return SecondsToTime(seconds,seconds>=60)
end
function util.IsTicketExpired(ticket)
    return ticket.expirationTime~=0 and ticket.expirationTime/1e6<GetServerTime()
end
function util.FormatTicket(club,id)
    local bnet=club.clubType==Enum.ClubType.BattleNet
    if not bnet and club.clubType~=Enum.ClubType.Character then return end
    local region=GetCurrentRegionName()
    local faction=UnitFactionGroup("player")
    local format
    if bnet then format=region=="CN" and COMMUNITIES_INVITE_MANAGER_TICKET_FORMAT_CN or COMMUNITIES_INVITE_MANAGER_TICKET_FORMAT
    else format=region=="CN" and COMMUNITIES_INVITE_MANAGER_TICKET_FORMAT_CHARACTER_CN or COMMUNITIES_INVITE_MANAGER_TICKET_FORMAT_CHARACTER end
    return format:format(id,region,faction)
end
bind("ClubTicketUtil",util)

local row={}
function row:OnUpdate()
    if self.Creator:IsTruncated() and self.Creator:IsMouseOver() then
        GameTooltip:SetOwner(self)
        GameTooltip:AddLine(self.Creator:GetText(),HIGHLIGHT_FONT_COLOR)
        GameTooltip:Show()
    else GameTooltip:Hide() end
end
function row:OnEnter()
    if era or InputUtil.IsMKBUIEnabled() then self.CopyLinkButton:Show() end
    if self.Creator:IsTruncated() then self:SetScript("OnUpdate",CommunitiesTicketEntryMixin.OnUpdate) end
end
function row:OnLeave()
    if not self.CopyLinkButton:IsMouseMotionFocus() then self.CopyLinkButton:Hide() end
    self:SetScript("OnUpdate",nil)
    GameTooltip:Hide()
end
function row:SetClubId(id) self.clubId=id end
function row:GetClubId() return self.clubId end
function row:GetTicketInfo() return self.ticketInfo end
local function expiry(ticket)
    if ticket.expirationTime==0 then return COMMUNITIES_INVITE_MANAGER_EXPIRES_NEVER end
    return ClubTicketUtil.FormatTimeRemaining(ticket.expirationTime)
end
function row:SetTicket(ticket)
    self.ticketInfo=ticket
    local info=C_Club.GetClubInfo(self:GetClubId())
    if not info then return end
    self.Creator:SetText(ticket.creator.name or "")
    self.Creator:SetTextColor(CommunitiesUtil.GetMemberRGB(ticket.creator))
    self.Link:SetText(ClubTicketUtil.FormatTicket(info,ticket.ticketId))
    local limit=ticket.allowedRedeemCount
    self.Uses:SetText(limit==0 and COMMUNITIES_INVITE_MANAGER_USES_UNLIMITED or COMMUNITIES_INVITE_MANAGER_USES_FORMAT:format(limit-ticket.currentRedeemCount,limit))
    self.Uses:SetTextColor((limit==0 and GRAY_FONT_COLOR or HIGHLIGHT_FONT_COLOR):GetRGB())
    self.Expires:SetText(expiry(ticket))
    self.Expires:SetTextColor((ticket.expirationTime==0 and GRAY_FONT_COLOR or HIGHLIGHT_FONT_COLOR):GetRGB())
end
function row:Refresh()
    local t=self:GetTicketInfo()
    if ClubTicketUtil.GetSecondsRemaining(t.expirationTime)>0 then self.Expires:SetText(ClubTicketUtil.FormatTimeRemaining(t.expirationTime)) end
end
function row:RevokeTicket()
    local id=self:GetTicketInfo().ticketId
    C_Club.DestroyTicket(self:GetClubId(),id)
    self:GetCommunitiesIniteManagerDialog():OnTicketRevoked(id)
end
function row:GetCommunitiesIniteManagerDialog() return self:GetParent():GetParent():GetParent():GetParent() end
bind("CommunitiesTicketEntryMixin",row)

local scroll={}
function scroll:OnLoad()
    self.ColumnDisplay:LayoutColumns({
        {title=COMMUNITIES_INVITE_MANAGER_COLUMN_TITLE_CREATOR,width=96},
        {title=COMMUNITIES_INVITE_MANAGER_COLUMN_TITLE_LINK,width=284},
        {title=COMMUNITIES_INVITE_MANAGER_COLUMN_TITLE_EXPIRES,width=75},
        {title=COMMUNITIES_INVITE_MANAGER_COLUMN_TITLE_USES,width=0},
    })
    if era then return end
    local previous
    for _,button in ipairs({self.ColumnDisplay:GetChildren()}) do
        SmartNavigation_AddJumpNavigationOverride(button,SMART_NAV_INPUT_DIRECTION.DOWN,function()
            if self.ScrollBox:GetFrameCount()>0 then
                SmartNavigation_SelectScrollBoxCurrentOrTop(self.ScrollBox)
                return true
            end
        end)
        if previous then SmartNavigation_AddBidirectionalJumpNavigationOverride(button,SMART_NAV_INPUT_DIRECTION.LEFT,previous) end
        previous=button
    end
end
bind("CommunitiesTicketManagerScrollFrameMixin",scroll)

local dialog={SetClubId=row.SetClubId,GetClubId=row.GetClubId}
function dialog:SetStreamId(id) self.streamId=id end
function dialog:GetStreamId() return self.streamId end
function dialog:SetUses(value) self.uses=value end
function dialog:GetUses() return self.uses end
function dialog:SetExpirationTime(value) self.expirationTime=value end
function dialog:GetExpirationTime() return self.expirationTime end
function dialog:OnLoad()
    self.tickets,self.revokedTickets={},{}
    self:SetUses(uses[3])
    self:SetExpirationTime(durations[2])
    local view=CreateScrollBoxListLinearView()
    view:SetElementInitializer("CommunitiesTicketEntryTemplate",function(button,data)
        button:SetClubId(self:GetClubId())
        button:SetTicket(data)
        if not era then button.RevokeButton:SetShown(InputUtil.IsMKBUIEnabled()) end
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.InviteManager.ScrollBox,self.InviteManager.ScrollBar,view)
    self.UsesDropdown:SetWidth(135)
    self.ExpiresDropdown:SetWidth(135)
    self:SetupUsesDropdown()
    self:SetupExpiresDropdown()
end
function dialog:CreateGamepadFooter()
    local function copy() SmartNavigation:GetCurrentButton().CopyLinkButton:Click() end
    local function revoke()
        SmartNavigation:GetCurrentButton().RevokeButton:Click()
        local box=self.InviteManager.ScrollBox
        if box:GetFrameCount()>0 then SmartNavigation_SelectScrollBoxCurrentOrTop(box)
        else SmartNavigation:SetTargetButtonForFrame(self,self.GenerateLinkButton) end
    end
    local copyBinding=GamepadSharedUtility.CreatePromptedBinding(GAMEPAD_FACE_LEFT,copy,COMMUNITIES_INVITE_MANAGER_COPY_LINK_BUTTON)
    local revokeBinding=GamepadSharedUtility.CreateTapOrHoldPromptedBinding(GAMEPAD_FACE_TOP,1,nil,revoke,COMMUNITIES_INVITE_MANAGER_REVOKE_INVITE)
    local footer=GamepadSharedUtility.CreatePromptedBindingFooter(self)
    for _,binding in ipairs({copyBinding,revokeBinding}) do
        binding:SetVisibilityType(PromptedBindingMixin.VISIBILITY_TYPE.ONLY_IF_USABLE)
        binding:AddButtonContext("ButtonContext_CommunitiesTicketEntryButton")
        footer:AddPromptedBinding(binding)
    end
    footer:AddStandardSelectPrompt()
    footer:AddStandardBackPrompt()
    footer:Finalize()
    return footer
end
function dialog:SmartNavigationCloseHandler() self.Close:Click() end
function dialog:SetupUsesDropdown()
    local function checked(n) return CommunitiesTicketManagerDialog:GetUses()==n end
    local function set(n) CommunitiesTicketManagerDialog:SetUses(n) end
    self.UsesDropdown:SetupMenu(function(_,root)
        root:SetTag("MENU_COMMUNITIES_DIALOG_USES")
        for _,n in ipairs(uses) do
            local text=n==0 and COMMUNITIES_INVITE_MANAGER_USES_UNLIMITED or COMMUNITIES_INVITE_MANAGER_USES:format(n)
            root:CreateRadio(text,checked,set,n)
        end
    end)
end
function dialog:SetupExpiresDropdown()
    local function checked(n) return CommunitiesTicketManagerDialog:GetExpirationTime()==n end
    local function set(n) CommunitiesTicketManagerDialog:SetExpirationTime(n) end
    self.ExpiresDropdown:SetupMenu(function(_,root)
        root:SetTag("MENU_COMMUNITIES_DIALOG_EXPIRES")
        for _,n in ipairs(durations) do
            local text=n==0 and COMMUNITIES_INVITE_MANAGER_EXPIRES_NEVER or SecondsToTime(n,true,true)
            root:CreateRadio(text,checked,set,n)
        end
    end)
end
function dialog:OnShow()
    self:SetExpanded(false)
    self.shouldGenerateDefaultLink=true
    FrameUtil.RegisterFrameForEvents(self,events)
    local info=C_Club.GetClubInfo(self:GetClubId())
    if info then
        self.DialogLabel:SetFormattedText(COMMUNITIES_INVITE_MANAGER_LABEL,info.name)
        self.IconRing:SetAtlas(self.clubType==Enum.ClubType.BattleNet and "communities-ring-blue" or "communities-ring-gold")
        C_Club.SetAvatarTexture(self.Icon,info.avatarId,info.clubType)
    end
    self:Update()
    C_Club.RequestTickets(self:GetClubId())
    self.refreshTicker=C_Timer.NewTicker(1,function() self:RemoveExpiredTickets(); self:Refresh() end)
    CommunitiesFrame:RegisterDialogShown(self)
end
function dialog:OnHide()
    FrameUtil.UnregisterFrameForEvents(self,events)
    self.refreshTicker:Cancel()
    self:ClearTickets()
end
function dialog:OnEvent(event,id,ticket)
    if event=="CLUB_TICKETS_RECEIVED" then self:UpdateTickets()
    elseif event=="CLUB_TICKET_CREATED" and id==self:GetClubId() then self:AddTicket(ticket); self:Update() end
end
function dialog:SortTickets()
    table.sort(self.tickets,function(a,b) return a.creationTime>b.creationTime end)
end
function dialog:UpdateTickets()
    local tickets=C_Club.GetTickets(self:GetClubId())
    if #tickets>0 then self.tickets=tickets; self:SortTickets()
    elseif self.shouldGenerateDefaultLink then self:GenerateDefaultLink() end
    self.shouldGenerateDefaultLink=false
    self:Update()
end
function dialog:AddTicket(ticket) table.insert(self.tickets,ticket); self:SortTickets() end
function dialog:ClearTickets() wipe(self.tickets) end
function dialog:GetTickets() return self.tickets end
function dialog:GetFirstTicketInfo() return self:GetTickets()[1] end
function dialog:RemoveExpiredTickets()
    local remaining
    for i,t in ipairs(self.tickets) do
        if ClubTicketUtil.IsTicketExpired(t) then
            if not remaining then
                remaining={}
                for j=1,i-1 do remaining[j]=self.tickets[j] end
            end
        elseif remaining then table.insert(remaining,t) end
    end
    if remaining then self.tickets=remaining; self:Update() end
end
function dialog:Update()
    self:RefreshLink()
    local tickets=self:GetTickets()
    self.LinkToChat:SetEnabled(#tickets>0)
    self.Copy:SetEnabled(#tickets>0)
    self.InviteManager.ScrollBox:SetDataProvider(CreateDataProvider(tickets))
end
function dialog:Refresh()
    self:RefreshLink()
    self.InviteManager.ScrollBox:ForEachFrame(function(button,data) button:SetTicket(data) end)
end
function dialog:OnTicketRevoked(id)
    for i,t in ipairs(self.tickets) do
        if t.ticketId==id then table.remove(self.tickets,i); break end
    end
    self:Update()
end
function dialog:SetExpanded(value)
    self:SetHeight(value and 584 or 282)
    self.MaximizeButton:SetShown(not value)
    self.ExpandLabel:SetShown(not value)
    for _,name in ipairs({"Separator","InviteManager","NewLinkLabel","ExpiresDropdownLabel","ExpiresDropdown","UsesDropdownLabel","UsesDropdown","GenerateLinkButton"}) do
        self[name]:SetShown(value)
    end
    if not era and InputUtil:IsGamepadUIEnabled() and SmartNavigation:GetActiveFrame()==self then SmartNavigation:SelectFirstButton() end
end
function dialog:GenerateDefaultLink() self:GenerateLink(uses[3],durations[2]) end
function dialog:GenerateLink(count,duration,stream)
    count=count or self:GetUses()
    duration=duration or self:GetExpirationTime()
    if count==0 then count=nil end
    if duration==0 then duration=nil end
    local id=self:GetClubId()
    C_Club.CreateTicket(id,count,duration,stream or self:GetStreamId(),C_Club.GetClubInfo(id).crossFaction)
end
function dialog:SendLinkToChat()
    local t,info=self:GetFirstTicketInfo(),C_Club.GetClubInfo(self:GetClubId())
    if t and info then
        local link=GetClubTicketLink(t.ticketId,info.name,info.clubType)
        if not ChatFrameUtil.InsertLink(link) then ChatFrameUtil.OpenChat(link) end
    end
end
function dialog:RefreshLink()
    local t=self:GetTickets()[1]
    if not t then
        self.LinkIDText:SetText("")
        self.UsesText:SetText("")
        self.ExpiresText:SetText("")
        return
    end
    if not C_Club.GetClubInfo(self:GetClubId()) then return end
    self.LinkIDText:SetText(t.ticketId)
    self.UsesText:SetText(t.allowedRedeemCount==0 and COMMUNITIES_INVITE_MANAGER_USES_UNLIMITED or t.allowedRedeemCount-t.currentRedeemCount)
    self.ExpiresText:SetText(expiry(t))
end
bind("CommunitiesTicketManagerDialogMixin",dialog)

-- The named dialog is a non-virtual XML frame. Initialize only on its first lookup.
function st.setupClubTickets(f)
    f:Hide()
    f:SetSize(633,484)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("TOP",UIParent,"TOP",0,-140)
    Mixin(f,CommunitiesTicketManagerDialogMixin)
    for _,key in ipairs({"DialogLabel","LinkIDText","ExpiresText","UsesText"}) do f[key]=f:CreateFontString(nil,"ARTWORK",key=="DialogLabel" and "GameFontHighlight" or "GameFontDisableSmall") end
    f.IconRing,f.Icon=f:CreateTexture(),f:CreateTexture()
    f.InviteManager=CreateFrame("Frame",nil,f,"CommunitiesTicketManagerScrollFrameTemplate")
    f.InviteManager:SetSize(633,185)
    f.InviteManager:SetPoint("BOTTOM",0,36)
    f.UsesDropdown=CreateFrame("DropdownButton",nil,f,"WowStyle1DropdownTemplate")
    f.ExpiresDropdown=CreateFrame("DropdownButton",nil,f,"WowStyle1DropdownTemplate")
    local function button(key,label,width,height,action)
        local b=CreateFrame("Button",nil,f,"UIPanelButtonTemplate")
        b:SetSize(width,height)
        b:SetText(label)
        b:SetScript("OnClick",action)
        f[key]=b
    end
    button("LinkToChat",COMMUNITIES_INVITE_MANAGER_LINK_TO_CHAT,120,22,function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        f:SendLinkToChat()
    end)
    button("Copy",COMMUNITIES_INVITE_MANAGER_COPY,120,22,function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        local id=f:GetClubId()
        local info=id and C_Club.GetClubInfo(id)
        if info then CopyToClipboard(ClubTicketUtil.FormatTicket(info,f.LinkIDText:GetText())) end
    end)
    button("GenerateLinkButton",COMMUNITIES_INVITE_MANAGER_GENERATE,190,22,function() f:GenerateLink() end)
    button("Close",CLOSE,80,20,function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE); f:Hide() end)
    f.MaximizeButton=CreateFrame("Button",nil,f,"UIPanelSquareButton")
    SquareButton_SetIcon(f.MaximizeButton,"DOWN")
    f.MaximizeButton:SetScript("OnClick",function() f:SetExpanded(true) end)
    for _,script in ipairs({"OnShow","OnHide","OnEvent"}) do f:SetScript(script,f[script]) end
    f:OnLoad()
end
