-- Blizzard_MainMenuBarBagButtons, Shared/BagsBar and Classic/BagsBarOverrides.
local st,installed,era=...
local function empty() end
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name=="_G" and key or name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_bagbar.lua"
            installed[#installed+1]=path
            if fn==empty then
                st.clientHooks=st.clientHooks or {}
                st.clientHooks[path]=true
            end
        end
    end
end

local bar={}
local function toggleShown(self)
    if era then return not self.hideExpandToggle end
    return self:ShouldShowExpandToggle()
end
function bar:OnLoad()
    self.initialHeight=self:GetHeight()
    local show=toggleShown(self)
    self.bagBarExpandToggleInitialWidth=show and BagBarExpandToggle:GetWidth() or 0
    self.bagBarExpandToggleInitialHeight=show and BagBarExpandToggle:GetHeight() or 0
    if not era and BagBarExpandToggle then BagBarExpandToggle:SetShown(show) end
    if C_GameRules.IsGameRuleActive(Enum.GameRule.BagsUIDisabled) then self:Hide(); return end
    EventUtil.ContinueOnVariablesLoaded(function() self:Layout() end)
    EventRegistry:RegisterCallback("MainMenuBarManager.OnExpandChanged",self.Layout,self)
    EventRegistry:RegisterCallback("ActionBarController.MainActionBarStateOverridden",self.MainActionBarStateOverridden,self)
end
function bar:IsHorizontal() return self.isHorizontal end
function bar:IsDirectionLeft() return self:IsHorizontal() and self.direction==Enum.BagsDirection.Left end
function bar:IsDirectionUp() return not self:IsHorizontal() and self.direction==Enum.BagsDirection.Up end
function bar:GetBagButtonAnchorPoints()
    local pad=self.bagPadding or 0
    if self:IsHorizontal() then
        if self:IsDirectionLeft() then return "RIGHT","LEFT",-pad,0 end
        return "LEFT","RIGHT",pad,0
    end
    if self:IsDirectionUp() then return "BOTTOM","TOP",0,pad end
    return "TOP","BOTTOM",0,-pad
end
function bar:GetBagBarLength()
    local horizontal,length=self:IsHorizontal(),0
    for i,b in MainMenuBarBagManager:EnumerateBagButtons() do
        length=length+(horizontal and b:GetWidth() or b:GetHeight())
        if i~=1 then length=length+(self.bagPadding or 0) end
    end
    if toggleShown(self) then
        length=length+(horizontal and self.bagBarExpandToggleInitialWidth or self.bagBarExpandToggleInitialHeight)
    end
    return length
end
function bar:Layout()
    local horizontal=self:IsHorizontal()
    for _,b in MainMenuBarBagManager:EnumerateBagButtons() do
        if b.UpdateOrientation then b:UpdateOrientation(horizontal) end
    end
    local length=self:GetBagBarLength()
    if horizontal then self:SetSize(length,self.initialHeight) else self:SetSize(self.initialHeight,length) end
    local point,to,x,y=self:GetBagButtonAnchorPoints()
    local prev=MainMenuBarBackpackButton
    prev:ClearAllPoints()
    prev:SetPoint(point,self,point)
    if toggleShown(self) then
        local w,h=self.bagBarExpandToggleInitialWidth,self.bagBarExpandToggleInitialHeight
        if not horizontal then w,h=h,w end
        BagBarExpandToggle:SetSize(w,h)
        BagBarExpandToggle:UpdateOrientation()
        BagBarExpandToggle:ClearAllPoints()
        BagBarExpandToggle:SetPoint(point,prev,to)
        prev=BagBarExpandToggle
    end
    for _,b in MainMenuBarBagManager:EnumerateBagButtons() do
        if b:IsShown() and b~=MainMenuBarBackpackButton then
            b:ClearAllPoints()
            b:SetPoint(point,prev,to,x,y)
            prev=b
        end
    end
    if not era and self.useDividers then self:UpdateDividers() end
end
function bar:UpdateDividers()
    if not self.HorizontalDividersPool then
        self.HorizontalDividersPool=CreateFramePool("FRAME",self,"HorizontalDividerTemplate")
        self.VerticalDividersPool=CreateFramePool("FRAME",self,"VerticalDividerTemplate")
    end
    self.HorizontalDividersPool:ReleaseAll()
    self.VerticalDividersPool:ReleaseAll()
    local pool=self.isHorizontal and self.HorizontalDividersPool or self.VerticalDividersPool
    local previous
    for _,b in MainMenuBarBagManager:EnumerateBagButtons() do
        if previous and b:IsShown() then
            local divider=pool:Acquire()
            divider:ClearAllPoints()
            local a,c="TOP","BOTTOM"
            if not self.isHorizontal then a,c="LEFT","RIGHT" end
            divider:SetPoint(a,b,a,0,0)
            divider:SetPoint(c,b,c,0,0)
            if self.isHorizontal then
                if self:IsDirectionLeft() then divider:SetPoint("LEFT",b,"RIGHT",-5,0)
                else divider:SetPoint("RIGHT",b,"LEFT",5,0) end
            elseif self:IsDirectionUp() then divider:SetPoint("TOP",b,"BOTTOM",0,5)
            else divider:SetPoint("BOTTOM",b,"TOP",0,-5) end
            divider:Show()
        end
        previous=b:IsShown()
    end
end
function bar:OnUpdateEndCaps(show) self:SetShown(show) end
bar.MainActionBarStateOverridden=era and function(self,value) self:SetShown(not value) end or empty
bind("BagsBarMixin",bar)
-- The named XML frame exists before the packaged mixins are installed.
if rawget(_G,"BagsBarMixin") and BagsBar then
    for name,method in pairs(BagsBarMixin) do
        if type(method)=="function" and not rawget(BagsBar,name) then BagsBar[name]=method end
    end
end

-- Classic/MainMenuBarBagButtons and Shared/MainMenuBarBagButtons.
local function bagID(self) return self:GetID()-CharacterBag0Slot:GetID()+1 end
local function freeSlots(button,count)
    local total=C_Container.CalculateTotalNumberOfFreeBagSlots()
    if total==3 then TriggerTutorial(59) elseif total==0 then TriggerTutorial(58) end
    button.freeSlots=total
    count:SetText(("(%s)"):format(total))
end
local globals={}
function globals.BackpackButton_OnModifiedClick(self)
    if IsModifiedClick("OPENALLBAGS") then ToggleAllBags() end
    if era then BackpackButton_UpdateChecked(self) end
end
function globals.PutKeyInKeyRing()
    for i=1,GetKeyRingSize() do
        if not C_Container.GetContainerItemInfo(KEYRING_CONTAINER,i) then
            C_Container.PickupContainerItem(KEYRING_CONTAINER,i)
            return
        end
    end
    UIErrorsFrame:AddMessage(NO_EMPTY_KEYRING_SLOTS,1,0.1,0.1,1)
end
local function show(self) PaperDollItemSlotButton_OnShow(self,true) end
local function hide(self) PaperDollItemSlotButton_OnHide(self) end
local function leave() GameTooltip:Hide(); ResetCursor() end
if era then
    local function check(self,id)
        for i=1,NUM_CONTAINER_FRAMES do
            local frame=_G["ContainerFrame"..i]
            if frame:GetID()==id and frame:IsShown() then self:SetChecked(true); return end
        end
        self:SetChecked(false)
    end
    function globals.BagSlotButton_UpdateChecked(self) check(self,bagID(self)) end
    function globals.BackpackButton_UpdateChecked(self) check(self,0) end
    function globals.BagSlotButton_OnClick(self)
        local id=bagID(self)
        if not PutItemInBag(self:GetID()) then ToggleBag(id) end
        BagSlotButton_UpdateChecked(self)
    end
    function globals.BagSlotButton_OnModifiedClick(self)
        if IsModifiedClick("OPENALLBAGS") and GetInventoryItemTexture("player",self:GetID()) then ToggleAllBags() end
        BagSlotButton_UpdateChecked(self)
    end
    function globals.BagSlotButton_OnEnter(self)
        GameTooltip:SetOwner(self,"ANCHOR_LEFT")
        if not GameTooltip:SetInventoryItem("player",self:GetID()) then
            GameTooltip:SetText(EQUIP_CONTAINER,1,1,1)
            return
        end
        local id=bagID(self)
        local k=GetBindingKey("TOGGLEBAG"..(5-id))
        if k then GameTooltip:AppendText(" "..NORMAL_FONT_COLOR_CODE.."("..k..")"..FONT_COLOR_CODE_CLOSE) end
        if not IsInventoryItemProfessionBag("player",C_Container.ContainerIDToInventoryID(id)) then
            for i=LE_BAG_FILTER_FLAG_EQUIPMENT,NUM_LE_BAG_FILTER_FLAGS do
                if C_Container.GetBagSlotFlag(id,i) then
                    GameTooltip:AddLine(BAG_FILTER_ASSIGNED_TO:format(BAG_FILTER_LABELS[i]))
                    break
                end
            end
        end
        GameTooltip:Show()
    end
    function globals.BagSlotButton_OnDrag(self)
        PickupBagFromSlot(self:GetID())
        BagSlotButton_UpdateChecked(self)
    end
    function globals.BackpackButton_OnClick(self)
        if not PutItemInBackpack() then ToggleBackpack() end
        BackpackButton_UpdateChecked(self)
    end
    function globals.MainMenuBarBackpackButton_UpdateFreeSlots()
        freeSlots(MainMenuBarBackpackButton,MainMenuBarBackpackButtonCount)
    end
    function globals.MainMenuBarBackpackButton_OnEvent(self,event,id,value)
        if event=="BAG_UPDATE" and id>=BACKPACK_CONTAINER and id<=NUM_BAG_SLOTS then
            MainMenuBarBackpackButton_UpdateFreeSlots()
        elseif event=="PLAYER_ENTERING_WORLD" then
            if not IsKeyRingEnabled() then KeyRingButton:Disable(); KeyRingButton:Hide() end
            MainMenuBarBackpackButtonCount:SetShown(GetCVar("displayFreeBagSlots")=="1")
            MainMenuBarBackpackButton_UpdateFreeSlots()
        elseif event=="CVAR_UPDATE" and id=="DISPLAY_FREE_BAG_SLOTS" then
            MainMenuBarBackpackButtonCount:SetShown(value=="1")
        elseif event=="INVENTORY_SEARCH_UPDATE" then
            self.searchOverlay:SetShown(C_Container.IsContainerFiltered(BACKPACK_CONTAINER))
        end
    end
    function globals.ItemAnim_OnLoad(self) self:RegisterEvent("ITEM_PUSH") end
    function globals.ItemAnim_OnEvent(self,event,id,icon)
        if event=="ITEM_PUSH" and self:GetID()==id then self.animIcon:SetTexture(icon); self.flyin:Play(true) end
    end
    function globals.ItemAnim_OnAnimFinished(self) self:Hide() end
    local function enable(value)
        for _,name in ipairs({"MainMenuBarBackpackButton","CharacterBag0Slot","CharacterBag1Slot","CharacterBag2Slot","CharacterBag3Slot"}) do
            _G[name]:SetEnabled(value)
            SetDesaturation(_G[name.."IconTexture"],not value)
        end
    end
    function globals.Enable_BagButtons() enable(true) end
    function globals.Disable_BagButtons() enable(false) end
    local slot={OnShow=show,OnHide=hide,OnLeave=leave}
    function slot:OnLoad()
        MainMenuBarBagManager:RegisterBagButton(self)
        ItemAnim_OnLoad(self)
        PaperDollItemSlotButton_OnLoad(self)
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("INVENTORY_SEARCH_UPDATE")
        self.isBag,self.UpdateTooltip,self.maxDisplayCount=1,BagSlotButton_OnEnter,999
        _G[self:GetName().."Count"]:SetPoint("BOTTOMRIGHT",-2,2)
        _G[self:GetName().."NormalTexture"]:SetSize(64,64)
        self:SetSize(37,37)
    end
    function slot:OnEvent(event,...)
        ItemAnim_OnEvent(self,event,...)
        if event=="BAG_UPDATE_DELAYED" then PaperDollItemSlotButton_Update(self)
        elseif event=="INVENTORY_SEARCH_UPDATE" then self.searchOverlay:SetShown(C_Container.IsContainerFiltered(bagID(self)))
        else PaperDollItemSlotButton_OnEvent(self,event,...) end
    end
    function slot:OnClick()
        if IsModifiedClick() then BagSlotButton_OnModifiedClick(self) else BagSlotButton_OnClick(self) end
    end
    function slot:OnDragStart() BagSlotButton_OnDrag(self) end
    function slot:OnReceiveDrag() BagSlotButton_OnClick(self) end
    function slot:OnEnter() BagSlotButton_OnEnter(self) end
    bind("BagSlotButtonMixin",slot)
end
bind("_G",globals)

-- Classic/Keyring and Camelot/MainMenuBarBagButtons.
local function rotate(self,angle)
    self:GetNormalTexture():SetRotation(angle)
    self:GetPushedTexture():SetRotation(angle)
    self:GetHighlightTexture():SetRotation(angle)
end
local function orient(self,horizontal)
    if horizontal then self:SetSize(self.initialWidth,self.initialHeight)
    else self:SetSize(self.initialHeight,self.initialWidth) end
    rotate(self,horizontal and 0 or math.pi/2)
end
local function keyInit(self)
    self:SetID(KEYRING_CONTAINER)
    self:RegisterForClicks("LeftButtonUp","RightButtonUp")
    self.initialWidth,self.initialHeight=self:GetWidth(),self:GetHeight()
end
local function keyClick()
    if CursorHasItem() then PutKeyInKeyRing() else ToggleBag(KEYRING_CONTAINER) end
end
local function keyDrag() if CursorHasItem() then PutKeyInKeyRing() end end
local function keyEnter(self)
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetText(KEYRING,HIGHLIGHT_FONT_COLOR.r,HIGHLIGHT_FONT_COLOR.g,HIGHLIGHT_FONT_COLOR.b)
    GameTooltip:AddLine()
end
local function keyLeave() GameTooltip:Hide() end
if era then
    bind("KeyringMixin",{
        OnLoad=function(self)
            if not IsKeyRingEnabled() then return end
            MainMenuBarBagManager:RegisterBagButton(self)
            ItemAnim_OnLoad(self)
            keyInit(self)
        end,
        OnEvent=function(self,...) ItemAnim_OnEvent(self,...) end,
        OnShow=function(self) self:GetParent():Layout() end,
        OnClick=keyClick,OnReceiveDrag=keyDrag,OnEnter=keyEnter,OnLeave=keyLeave,UpdateOrientation=orient,
    })
    return
end

local function itemPush(self,id,icon)
    if self:GetID()==id then self.AnimIcon:SetTexture(icon); self.FlyIn:Play(true) end
end
local function atlases(atlas) return function() return atlas,atlas,atlas end end
local key={BagSlotOnShow=empty,BagSlotOnHide=empty,SetBarExpanded=empty,BagSlotOnDragStart=empty,
    BagSlotOnClick=keyClick,BagSlotOnEnter=keyEnter,BagSlotOnLeave=keyLeave,BagSlotOnReceiveDrag=keyDrag,
    UpdateOrientation=orient,GetSlotAtlases=atlases("UI-HUD-ActionBar-IconFrame-Small")}
function key:OnLoadInternal()
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("BAG_UPDATE")
    self:RegisterEvent("INVENTORY_SEARCH_UPDATE")
    if not C_ActionBar.ShouldShowKeyring() then KeyRingButton:Hide(); KeyRingButton:Disable() end
    self:UpdateTextures()
    self.Count:ClearAllPoints()
    self.Count:SetPoint("CENTER",0,-10)
    keyInit(self)
end
function key:TriggerTutorial()
    if HasKey() and not GetCVarBool("showKeyring") then
        TriggerTutorial(50)
        SetButtonPulse(self,60,1)
        SetCVar("showKeyring",1)
        if InputUtil.IsGamepadUIEnabled() then STARTING_BAG_INDEX=KEYRING_CONTAINER end
    end
end
function key:OnBagUpdate()
    if C_ActionBar.ShouldShowKeyring() then
        self.bagAtlas=GetCVarBool("showKeyring") and "UI-HUD-ActionBar-Keyring-Small" or "UI-HUD-ActionBar-IconFrame-Slot-Small"
        self:UpdateTextures()
    end
end
function key:BagSlotOnEvent(event,...)
    if event=="ITEM_PUSH" then itemPush(self,...) end
    if event=="PLAYER_ENTERING_WORLD" or event=="INVENTORY_SEARCH_UPDATE" then self:UpdateBagMatchesSearch() end
    if event=="PLAYER_ENTERING_WORLD" or event=="BAG_UPDATE" then self:TriggerTutorial(); self:OnBagUpdate() end
end
bind("KeyRingMixin",key)
bind("GamepadKeyRingMixin",{
    BagSlotOnLoad=function(self)
        self:RegisterEvent("ITEM_PUSH")
        self:SetBagID(KEYRING_CONTAINER)
        self:OnLoadInternal()
    end,
    GetBagID=function() return KEYRING_CONTAINER end,BagSlotOnClick=keyDrag,OnClick=empty,UpdateOrientation=empty,
    BagSlotOnEnter=function(self) EventRegistry:TriggerEvent("BagSlot.OnEnter",self); keyEnter(self) end,
    BagSlotOnLeave=function(self) EventRegistry:TriggerEvent("BagSlot.OnLeave",self); keyLeave() end,
})
bind("GamepadKeyRingMixin",key)

local function events(self)
    self:RegisterEvent("ITEM_PUSH")
    EventRegistry:RegisterCallback("ContainerFrame.CloseBag",self.UpdateBagButtonHighlight,self)
    EventRegistry:RegisterCallback("ContainerFrame.OpenBag",self.UpdateBagButtonHighlight,self)
end
local slot={BagSlotOnShow=show,BagSlotOnHide=hide,GetSlotAtlases=atlases("ui-hud-actionbar-iconframe-bags")}
function slot:BagSlotOnLoad()
    MainMenuBarBagManager:RegisterBagButton(self)
    events(self)
    self:OnLoadInternal()
end
function slot:OnLoadInternal()
    PaperDollItemSlotButton_OnLoad(self)
    self:RegisterForClicks("AnyUp")
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("INVENTORY_SEARCH_UPDATE")
    self.isBag,self.maxDisplayCount,self.UpdateTooltip=1,999,self.BagSlotOnEnter
    self.Count:ClearAllPoints()
    self.Count:SetPoint("BOTTOMRIGHT",-2,2)
    self:RegisterBagButtonUpdateItemContextMatching()
end
function slot:BagSlotOnEvent(event,...)
    if event=="ITEM_PUSH" then itemPush(self,...)
    elseif event=="PLAYER_ENTERING_WORLD" or event=="INVENTORY_SEARCH_UPDATE" then self:UpdateBagMatchesSearch()
    elseif event=="BAG_UPDATE_DELAYED" then PaperDollItemSlotButton_Update(self)
    else PaperDollItemSlotButton_OnEvent(self,event,...) end
end
function slot:GetBagID()
    if self:GetID()==Enum.BagIndex.Backpack then return Enum.BagIndex.Backpack end
    return bagID(self)
end
function slot:BagSlotOnClick()
    if KeybindFrames_InQuickKeybindMode() then return end
    if IsModifiedClick() then
        if IsModifiedClick("OPENALLBAGS") and self:HasBagEquipped() then ToggleAllBags() end
    elseif not self:PutItemInBag() then ToggleBag(self:GetBagID()) end
end
function slot:PutItemInBag() return PutItemInBag(self:GetID()) end
function slot:BagSlotOnDragStart() PickupBagFromSlot(self:GetID()) end
function slot:BagSlotOnReceiveDrag() self:PutItemInBag() end
function slot:BagSlotOnEnter() EventRegistry:TriggerEvent("BagSlot.OnEnter",self); self:OnEnterInternal() end
function slot:BagSlotOnLeave() EventRegistry:TriggerEvent("BagSlot.OnLeave",self); leave() end
local function binding(command)
    local k=command and GetBindingKey(command)
    if k then GameTooltip:AppendText(NORMAL_FONT_COLOR:WrapTextInColorCode(" ("..GetBindingText(k)..")")) end
end
function slot:OnEnterInternal()
    if KeybindFrames_InQuickKeybindMode() then return end
    GameTooltip:SetOwner(self,"ANCHOR_LEFT")
    if GameTooltip:SetInventoryItem("player",self:GetID()) then
        binding(self.commandName)
        local id=self:GetBagID()
        if ContainerFrame_CanContainerUseFilterMenu(id) then
            local list=ContainerFrameSettingsManager:GenerateFilterList(id)
            if list then GameTooltip_AddNormalLine(GameTooltip,BAG_FILTER_ASSIGNED_TO:format(list),true) end
        end
    else
        local title=ContainerFrame_IsReagentBag(self:GetBagID()) and EQUIP_CONTAINER_REAGENT or EQUIP_CONTAINER
        GameTooltip:SetOwner(self,"ANCHOR_LEFT")
        GameTooltip_SetTitle(GameTooltip,title)
    end
    GameTooltip:Show()
end
function slot:UpdateBagMatchesSearch() self:SetMatchesSearch(not C_Container.IsContainerFiltered(self:GetBagID())) end
function slot:UpdateBagButtonHighlight(frame)
    if not self.UpdateBorderAtlases and frame:MatchesBagID(self:GetBagID()) then
        self.SlotHighlightTexture:SetShown(frame:IsShown())
    end
end
function slot:GetItemContextMatchResult() return ItemButtonUtil.GetItemContextMatchResultForContainer(self:GetBagID()) end
function slot:GetIsBarExpanded() return MainMenuBarBagManager:ShouldBarExpand() end
function slot:HasBagEquipped() return GetInventoryItemTexture("player",self:GetID())~=nil end
function slot:IsBackpack() return false end
function slot:IsExtended() return false end
function slot:UpdateItemContextOverlayTextures(mode)
    if mode then self.ItemContextOverlay:SetColorTexture(0,0,0,0.8); self.ItemContextOverlay:SetAllPoints() end
end
function slot:SetItemButtonTexture(texture)
    ItemButtonMixin.SetItemButtonTexture(self,texture)
    self:UpdateTextures()
end
function slot:SetItemButtonQuality() self:UpdateTextures() end
function slot:SetBarExpanded(value) self:SetShown(value) end
function slot:UpdateTextures()
    local size=ContainerFrame_GetContainerNumSlots(self:GetBagID())
    local filled,vacant,highlight=self:GetSlotAtlases()
    if self.bagIcon then self.icon:SetTexture(self.bagIcon); self.icon:Show()
    elseif self.bagAtlas then self.icon:SetAtlas(self.bagAtlas); self.icon:Show() end
    for _,tex in ipairs({self:GetNormalTexture(),self:GetPushedTexture()}) do
        tex:SetPoint("TOPLEFT",self,"TOPLEFT")
        tex:SetSize(self.normalAndPushedTextureWidth or 46,self.normalAndPushedTextureHeight or 46)
        tex:SetAtlas(size and size>0 and filled or vacant)
    end
    local texture=self:GetHighlightTexture()
    texture:SetAllPoints(self)
    texture:SetBlendMode("ADD")
    texture:SetAlpha(0.4)
    texture:SetAtlas(highlight)
    self.SlotHighlightTexture:SetAtlas(highlight)
    if self.UpdateBorderAtlases then self:UpdateBorderAtlases() end
end
bind("BaseBagSlotButtonMixin",slot)

local pack={BagSlotOnShow=empty,BagSlotOnHide=empty,SetBarExpanded=empty,BagSlotOnDragStart=empty}
function pack:OnLoadInternal()
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","BAG_UPDATE","AZERITE_EMPOWERED_ITEM_LOOTED","INVENTORY_SEARCH_UPDATE","CVAR_UPDATE"}) do
        self:RegisterEvent(event)
    end
    self:UpdateTextures()
    self.FreeSlots:ClearAllPoints()
    self.FreeSlots:SetPoint("CENTER",0,-10)
end
function pack:OnEnterInternal()
    if KeybindFrames_InQuickKeybindMode() then return end
    GameTooltip:SetOwner(self,"ANCHOR_LEFT")
    GameTooltip_SetTitle(GameTooltip,BACKPACK_TOOLTIP)
    binding("TOGGLEBACKPACK")
    GameTooltip:AddLine(NUM_FREE_SLOTS:format(self.freeSlots or 0))
    GameTooltip:Show()
end
function pack:IsBackpack() return true end
function pack:HasBagEquipped() return true end
function pack:PutItemInBag() return PutItemInBackpack() end
function pack:UpdateFreeSlots() freeSlots(self,self.FreeSlots) end
function pack:SetCountShown(shown) self.FreeSlots:SetShown(shown) end
function pack:OnBagUpdate(id)
    if id>=BACKPACK_CONTAINER and id<=NUM_TOTAL_EQUIPPED_BAG_SLOTS then
        C_Timer.After(0,function() self:UpdateFreeSlots() end)
    end
end
function pack:OnPlayerEnteringWorld()
    self:SetCountShown(GetCVar("displayFreeBagSlots")=="1")
    self:UpdateFreeSlots()
end
function pack:BackpackOnEvent(event,id)
    if event=="BAG_UPDATE" then self:OnBagUpdate(id)
    elseif event=="PLAYER_ENTERING_WORLD" then self:OnPlayerEnteringWorld()
    elseif event=="AZERITE_EMPOWERED_ITEM_LOOTED" then self:OnAzeriteEmpoweredItemLooted()
    elseif event=="CVAR_UPDATE" and id=="displayFreeBagSlots" then self:SetCountShown(GetCVar(id)=="1") end
end
function pack:OnAzeriteEmpoweredItemLooted()
    local flag=LE_FRAME_TUTORIAL_AZERITE_ITEM_IN_BAG
    if GetCVarBitfield("closedInfoFrames",flag) then return end
    if AzeriteUtil.AreAnyAzeriteEmpoweredItemsEquipped() then
        SetCVarBitfield("closedInfoFrames",flag,true)
        return
    end
    if HelpTip:IsShowing(self,AZERITE_TUTORIAL_ITEM_IN_BAG) then return end
    C_Timer.After(0.5,function()
        if HelpTip:IsShowing(self,AZERITE_TUTORIAL_ITEM_IN_BAG) then return end
        for _,b in MainMenuBarBagManager:EnumerateBagButtons() do
            if AzeriteUtil.DoesBagContainAnyAzeriteEmpoweredItems(b:GetBagID()) then
                MainMenuMicroButton_SetAlertsEnabled(false,"backpack")
                HelpTip:Show(self,{text=AZERITE_TUTORIAL_ITEM_IN_BAG,buttonStyle=HelpTip.ButtonStyle.Close,
                    cvarBitfield="closedInfoFrames",bitfieldFlag=flag,targetPoint=HelpTip.Point.LeftEdgeCenter,offsetX=8,
                    onHideCallback=function() MainMenuMicroButton_SetAlertsEnabled(true,"backpack") end},b)
                break
            end
        end
    end)
end
function pack:UpdateItemContextOverlayTextures(mode)
    if not mode then return end
    self.ItemContextOverlay:SetColorTexture(0,0,0,0.8)
    if self.buttonShape=="circle" then
        self.CircleMask:ClearAllPoints()
        self.CircleMask:SetPoint("TOPLEFT",self,"TOPLEFT",4,-4)
        self.CircleMask:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",-6,6)
    end
end
bind("MainMenuBarBackpackMixin",pack)
bind("MainMenuBarBackpackMixin",slot)
bind("CharacterReagentBagMixin",{GetSlotAtlases=atlases("UI-HUD-ActionBar-IconFrame"),SetBarExpanded=empty})
bind("BagSlotItemFlyInMixin",{
    OnPlay=function(self) self:GetParent().AnimIcon:Show() end,
    OnFinished=function(self) self:GetParent().AnimIcon:Hide() end,
})

local toggle={}
function toggle:OnClick() MainMenuBarBagManager:ToggleExpandBar() end
function toggle:GetRotation()
    local expanded=not not MainMenuBarBagManager:ShouldBarExpand()
    if BagsBar:IsHorizontal() then return BagsBar:IsDirectionLeft()==expanded and math.pi or 0 end
    return BagsBar:IsDirectionUp()==expanded and math.pi/2 or 3*math.pi/2
end
function toggle:UpdateOrientation() rotate(self,self:GetRotation()) end
bind("BagBarExpandToggleMixin",toggle)

local pad={}
function pad:HasBag()
    if self:IsBackpack() or self:GetBagID()==KEYRING_CONTAINER then return true end
    return self:HasBagEquipped()
end
function pad:TryOpenBagMenu(button)
    if button~="RightButton" then return false end
    if self:HasBag() and not CursorHasItem() then self.BagDropdownButton:OpenMenu() end
    return true
end
function pad:IsAmmunitionBag()
    if self:IsBackpack() then return false end
    local id=GetInventoryItemID("player",self:GetID())
    if id~=self.ammunitionBagItemID then
        self.ammunitionBagItemID=id
        local class=id and select(6,C_Item.GetItemInfoInstant(id))
        self.isAmmunitionBag=class==Enum.ItemClass.Quiver
    end
    return self.isAmmunitionBag or false
end
function pad:UpdateItemCount()
    local ammo=self:IsAmmunitionBag()
    self.minDisplayCount=ammo and -1 or nil
    if ammo or self:GetBagID()==KEYRING_CONTAINER or not self:HasBag() then return end
    self.Count:SetText(("(%s)"):format(C_Container.GetContainerNumFreeSlots(self:GetBagID())))
    self.Count:Show()
end
function pad:UpdateBorderAtlases()
    local hasBag=self:HasBag()
    if hasBag then
        local prefix=self.isCollapsed and "BagSlotFrame_Collapsed_" or "BagSlotFrame_Expanded_"
        self:GetNormalTexture():SetAtlas(prefix.."Default")
        self:GetPushedTexture():SetAtlas(prefix..(self.isCollapsed and "Pushed" or "Pushed_"))
        self:GetDisabledTexture():SetAtlas(prefix.."Disabled")
        self:GetHighlightTexture():SetAtlas(prefix.."Hover")
    end
    self.SlotHighlightTexture:SetShown(not hasBag)
    self:UpdateItemCount()
end
bind("GamepadBagSlotMixin",pad)
local padBar={}
function padBar:GetBagButton(id)
    if not InputUtil.IsGamepadUIEnabled() then return end
    if id==KEYRING_CONTAINER and GetCVarBool("showKeyring") then return self.KeyRingButton end
    return self.BagButtonArray[id+1]
end
local function unequip(self,id)
    PickupBagFromSlot(C_Container.ContainerIDToInventoryID(id))
    for i=BACKPACK_CONTAINER,NUM_BAG_SLOTS do
        if i~=id then
            local free,family=C_Container.GetContainerNumFreeSlots(i)
            local bag=free and free>0 and family==0 and self:GetBagButton(i)
            if bag then
                if i==BACKPACK_CONTAINER then PutItemInBackpack() else PutItemInBag(bag:GetID(),false) end
                return
            end
        end
    end
    PutItemInBackpack()
end
function padBar:OnLoad()
    for id=0,NUM_TOTAL_BAG_FRAMES do
        local button=self:GetBagButton(id)
        if button then
            local dropdown=button.BagDropdownButton
            dropdown:ClearAllPoints()
            dropdown:SetPoint("TOPRIGHT",button,"TOPRIGHT",0,0)
            dropdown:SetMouseClickEnabled(false)
            dropdown:SetMouseMotionEnabled(false)
            dropdown:SetupMenu(function(_,root)
                ContainerFrame_AddButtons_BagFilters(root,id)
                ContainerFrame_AddButtons_BagCleanup(root,id)
                if id>0 then
                    root:CreateDivider()
                    root:CreateButton(CONTEXT_ACTION_LABEL_UNEQUIP_BAG,function() unequip(self,id) end)
                end
            end)
            if not InputUtil.IsGamepadUIEnabled() then button:Hide() end
        end
    end
    local ring=GamepadBagBar and GamepadBagBar:GetBagButton(KEYRING_CONTAINER)
    if ring then ring.isCollapsed=true; ring:UpdateBorderAtlases() end
end
bind("GamepadBagBarMixin",padBar)
local function gamepadClick(self,button)
    if self:TryOpenBagMenu(button) then return end
    if CursorHasItem() then self:PutItemInBag() else PickupBagFromSlot(self:GetID()) end
end
bind("GamepadBagSlotButtonMixin",{
    BagSlotOnLoad=function(self) self:RegisterEvent("ITEM_PUSH"); self:OnLoadInternal() end,
    BagSlotOnClick=gamepadClick,
})
bind("GamepadBagSlotButtonMixin",slot)
bind("GamepadCharacterReagentBagMixin",{
    BagSlotOnLoad=function(self) events(self); self:OnLoadInternal() end,
    BagSlotOnClick=gamepadClick,SetBarExpanded=empty,
})
bind("GamepadBackpackButtonMixin",{
    BagSlotOnLoad=function(self) events(self); self:UpdateItemContextMatching(); self:OnLoadInternal() end,
    BagSlotOnClick=function(self,button)
        if not self:TryOpenBagMenu(button) and CursorHasItem() then self:PutItemInBag() end
    end,
    SetCountShown=empty,
})
bind("GamepadBackpackButtonMixin",pack)
bind("GamepadBackpackButtonMixin",slot)
