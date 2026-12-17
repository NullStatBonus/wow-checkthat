-- Forever Blizzard_SocialUI/Mainline/SocialUITemplates.lua, ignore list.
local st,installed,era=...
if era or not rawget(_G,"SocialUIIgnoreListMixin") then return end
local function bind(name,methods)
    local target=_G[name]
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_socialignore.lua"
            installed[#installed+1]=path
        end
    end
end

local list={}
local events={"IGNORELIST_UPDATE","BN_BLOCK_LIST_UPDATED"}
function list:OnLoad()
    self:InitializeUserScaledSizing()
    self:InitializeFrameVisuals()
    self:InitializeScrollBox()
    self:InitializeButtons()
end
function list:InitializeUserScaledSizing()
    UserScaledElementMixin.OnLoad_UserScaledElement(self)
    SocialUIScrollableElementExtentPreviewerMixin.OnLoad(self)
end
function list:InitializeFrameVisuals()
    ButtonFrameTemplate_HidePortrait(self)
    self:SetTitle(SOCIAL_UI_IGNORE_LIST_TITLE)
    self.TopTileStreaks:Hide()
    self.Inset:ClearAllPoints()
    self.Inset:SetPoint("TOPLEFT",self,"TOPLEFT",11,-28)
    self.Inset:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",-6,0)
    self.Inset:SetPoint("BOTTOM",self.BlockButton,"TOP",0,6)
    self.ScrollBox:ClearAllPoints()
    self.ScrollBox:SetPoint("TOPLEFT",self.Inset,5,-5)
    self.ScrollBox:SetPoint("BOTTOMRIGHT",self.Inset,-22,2)
end
function list:InitializeScrollBox()
    local header,row="SocialUIIgnoreListHeaderTemplate","SocialUIIgnoreListEntryTemplate"
    self:RegisterScrollableTemplatesForExtentPreview({header,row})
    local function initHeader(button,data) button:Initialize(data) end
    local function initEntry(button,data)
        button:SetScript("OnClick",function() self.selectionBehavior:SelectElementData(data) end)
        button:Initialize(data)
    end
    local view=CreateScrollBoxListLinearView(0,0,0,0,1)
    view:SetElementFactory(function(factory,data)
        if data.headerText~=nil then factory(header,initHeader) else factory(row,initEntry) end
    end)
    view:SetElementExtentCalculator(function(_,data)
        return self:GetTemplateExtent(data.headerText~=nil and header or row) or 0
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
    self.selectionBehavior=ScrollUtil.AddSelectionBehavior(self.ScrollBox,SelectionBehaviorFlags.Intrusive)
    self.selectionBehavior:RegisterCallback(SelectionBehaviorMixin.Event.OnSelectionChanged,self.OnSelectionChanged,self)
end
function list:InitializeButtons()
    self:InitializeBlockButton()
    self:InitializeUnblockButton()
    self:InitializeCloseButton()
end
function list:InitializeBlockButton()
    self.BlockButton:SetScript("OnClick",function() self:BlockPlayer() end)
end
function list:InitializeUnblockButton()
    self.UnblockButton:SetScript("OnClick",function() self:UnblockSelected() end)
end
function list:InitializeCloseButton()
    self.onCloseCallback=GenerateClosure(self.SocialUIRequestHideSideWindow,self)
end
function list:OnShow()
    FrameUtil.RegisterFrameForEvents(self,events)
    EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated",self.OnIgnoreListTextScaleUpdated,self)
    self:ClearTemplateExtentCache()
    self:FullRefresh()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
end
function list:OnHide()
    FrameUtil.UnregisterFrameForEvents(self,events)
    EventRegistry:UnregisterCallback("TextSizeManager.OnTextScaleUpdated",self)
    PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
end
function list:OnEvent() self:FullRefresh() end
function list:OnIgnoreListTextScaleUpdated() if self:IsShown() then self:FullRefresh() end end
function list:FullRefresh()
    self:ClearTemplateExtentCache()
    self:RefreshDataProvider()
    self:SelectFirstEntryIfNoneSelected()
    self:RefreshButtons()
end
function list:RefreshDataProvider()
    local data=CreateDataProvider()
    local function group(count,title,kind)
        if count<=0 then return end
        data:Insert({headerText=title})
        for i=1,count do data:Insert({blockType=kind,blockIndex=i}) end
    end
    group(C_FriendList.GetNumIgnores(),SOCIAL_UI_IGNORE_LIST_IGNORE_HEADER,Enum.SocialUIBlockType.Ignore)
    group(BNGetNumBlocked(),SOCIAL_UI_IGNORE_LIST_BATTLE_NET_BLOCK_HEADER,Enum.SocialUIBlockType.BattleNetInviteBlock)
    self.ScrollBox:SetDataProvider(data,ScrollBoxConstants.RetainScrollPosition)
end
function list:RefreshButtons()
    self.UnblockButton:SetEnabled(self.selectionBehavior:HasSelection())
end
function list:SelectFirstEntryIfNoneSelected()
    if not self.selectionBehavior:HasSelection() then
        self.selectionBehavior:SelectFirstElementData(function(data) return data.blockType~=nil end)
    end
end
function list:OnSelectionChanged(data,selected)
    if not data or not data.blockType then return end
    if selected then
        if data.blockType==Enum.SocialUIBlockType.Ignore then C_FriendList.SetSelectedIgnore(data.blockIndex)
        elseif data.blockType==Enum.SocialUIBlockType.BattleNetInviteBlock then BNSetSelectedBlock(data.blockIndex) end
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end
    local entry=self.ScrollBox:FindFrame(data)
    if entry then entry:SetSelected(selected) end
    self:RefreshButtons()
end
function list:BlockPlayer()
    if not UnitCanCooperate("player","target") or not UnitIsHumanPlayer("target") then
        StaticPopup_Show("ADD_IGNORE")
        return
    end
    local name=NameUtil.GetUnmodifiedUnitFullName("target")
    C_FriendList.AddIgnore(name)
    PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
end
function list:UnblockSelected()
    local data=self.selectionBehavior:GetFirstSelectedElementData()
    if not data then return end
    if data.blockType==Enum.SocialUIBlockType.Ignore then
        C_FriendList.DelIgnoreByIndex(C_FriendList.GetSelectedIgnore())
    elseif data.blockType==Enum.SocialUIBlockType.BattleNetInviteBlock then
        local id=BNGetBlockedInfo(BNGetSelectedBlock())
        C_BattleNet.SetBlocked(id,false)
    end
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end
bind("SocialUIIgnoreListMixin",list)

local header={}
function header:Initialize(data)
    self.elementData=data
    self:RefreshText()
end
function header:RefreshText() self.Text:SetText(self.elementData.headerText or "") end
bind("SocialUIIgnoreListHeaderMixin",header)

local entry={}
function entry:Initialize(data)
    self.elementData=data
    self:FullRefresh()
end
function entry:GetBlockType() return self.elementData and self.elementData.blockType end
function entry:GetBlockIndex() return self.elementData and self.elementData.blockIndex end
function entry:FullRefresh()
    self:RefreshName()
    self:RefreshSelected()
end
function entry:RefreshName()
    if self.elementData then
        self.Name:SetText(SocialUIUtil.GetBlockedName(self.elementData.blockType,self.elementData.blockIndex))
    end
end
function entry:RefreshSelected()
    self:SetSelected(SelectionBehaviorMixin.IsElementDataIntrusiveSelected(self.elementData))
end
function entry:SetSelected(selected) self:SetHighlightLocked(selected) end
bind("SocialUIIgnoreListEntryMixin",entry)
