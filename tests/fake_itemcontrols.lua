-- Blizzard_ItemButton shared template and Forever effects.
local st,installed,era=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_itemcontrols.lua"
            installed[#installed+1]=path
        end
    end
end

local button={}
function button:PostOnLoad()
    self:GetNormalTexture():AddMaskTexture(self.Mask)
    self:GetPushedTexture():AddMaskTexture(self.Mask)
    self:GetItemButtonIconTexture():AddMaskTexture(self.Mask)
end
function button:OnItemContextChanged() self:UpdateItemContextMatching() end
function button:PostOnShow()
    self:UpdateItemContextMatching()
    if self.GetItemContextMatchResult~=nil then
        ItemButtonUtil.RegisterCallback(ItemButtonUtil.Event.ItemContextChanged,self.OnItemContextChanged,self)
    end
end
function button:PostOnHide()
    ItemButtonUtil.UnregisterCallback(ItemButtonUtil.Event.ItemContextChanged,self)
end
function button:OnUpdateItemContextMatching(bag)
    if self:GetBagID()==bag then self:UpdateItemContextMatching() end
end
function button:RegisterBagButtonUpdateItemContextMatching()
    assert(self:GetBagID()~=nil)
    EventRegistry:RegisterCallback("ItemButton.UpdateItemContextMatching",self.OnUpdateItemContextMatching,self)
end
function button:SetMatchesSearch(matches)
    self.matchesSearch=matches
    self:UpdateItemContextOverlay()
end
function button:GetMatchesSearch() return self.matchesSearch end
function button:UpdateItemContextMatching()
    if self.GetItemContextMatchResult~=nil then self.itemContextMatchResult=self:GetItemContextMatchResult()
    else self.itemContextMatchResult=ItemButtonUtil.ItemContextMatchResult.DoesNotApply end
    self:UpdateItemContextOverlay()
end
function button:GetItemContextOverlayMode()
    local r,mode=ItemButtonUtil.ItemContextMatchResult,ItemButtonConstants.ContextMatch
    local result=self.itemContextMatchResult
    if self.matchesSearch==false or (result~=r.DoesNotApply and result~=r.Match) then return mode.Standard end
    if result==r.Match and self.showMatchHighlight then
        local ctx,c=ItemButtonUtil.GetItemContext(),ItemButtonUtil.ItemContextEnum
        if ctx==c.PickRuneforgeBaseItem or ctx==c.SelectRuneforgeItem or ctx==c.SelectRuneforgeUpgradeItem then
            return mode.RuneForging
        end
    end
    return nil
end
function button:UpdateItemContextOverlay()
    self:UpdateCraftedProfessionsQualityShown()
    local mode=self:GetItemContextOverlayMode()
    if mode then self:UpdateItemContextOverlayTextures(mode) end
    self.ItemContextOverlay:SetShown(mode~=nil)
end
function button:UpdateItemContextOverlayTextures(mode)
    local overlay=self.ItemContextOverlay
    if mode==ItemButtonConstants.ContextMatch.Standard then
        overlay:SetColorTexture(0,0,0,.8)
        overlay:SetAllPoints()
    elseif mode==ItemButtonConstants.ContextMatch.RuneForging then
        overlay:SetAtlas("runecarving-icon-bag-item-glow",TextureKitConstants.UseAtlasSize)
        overlay:ClearAllPoints()
        overlay:SetPoint("CENTER")
    end
end
function button:Reset()
    self:SetItemButtonCount(nil)
    self:SetItemButtonTexture()
    self:SetItemButtonQuality()
    self.item,self.itemLink=nil,nil
    self:SetItemSource(nil)
    self.noProfessionQualityOverlay,self.professionQualityOverlayOverride=false,nil
    self.isProfessionItem,self.isCraftedItem=false,false
    EventRegistry:UnregisterCallback("ItemButton.UpdateCraftedProfessionQualityShown",self.UpdateCraftedProfessionsQualityShown,self)
    ClearItemButtonOverlay(self)
end
function button:SetItemLocation(loc)
    self:SetItemSource(loc)
    if loc==nil or not C_Item.DoesItemExist(loc) then
        self:SetItemInternal(nil)
        return loc==nil
    end
    return self:SetItemInternal(C_Item.GetItemLink(loc))
end
function button:SetItem(item)
    self:SetItemSource(nil)
    return self:SetItemInternal(item)
end
function button:SetItemInternal(item)
    self.item=item
    if not item then self:Reset(); return true end
    local link,quality,icon=self:GetItemInfo()
    self.itemLink=link
    if link==nil then
        self.pendingInfo={item=self.item,itemLocation=self.itemLocation}
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        self:Reset()
    else
        self.pendingItem=nil -- Shared template clears pendingItem, leaving pendingInfo intact.
        self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        self:SetItemButtonTexture(icon)
        self:SetItemButtonQuality(quality,link)
    end
    return true
end
function button:PostOnEvent(event)
    local pending=self.pendingInfo
    if event=="GET_ITEM_INFO_RECEIVED" and pending then
        if pending.itemLocation then self:SetItemLocation(pending.itemLocation)
        else self:SetItemInternal(pending.item) end
    end
end
bind("ItemButtonMixin",button)
if era then return end

local circle,anim={},{}
function circle:SetItemButtonQuality(quality)
    ClearItemButtonOverlay(self)
    if not quality then SetItemButtonBorder(self); return end
    local data=ColorManager.GetAtlasDataForAuctionHouseItemQuality(quality)
    SetItemButtonBorder(self,data.atlas,true)
    local color=data.overrideColor
    if color then SetItemButtonBorderVertexColor(self,color.r,color.g,color.b)
    else SetItemButtonBorderVertexColor(self,1,1,1) end
end
bind("CircularGiantItemButtonMixin",circle)

local events={"ENCHANT_SPELL_COMPLETED"}
function anim:OnLoad()
    if self.AugmentBorderAnim then
        self.AugmentBorderAnim:SetScript("OnFinished",function() self.AugmentBorderAnimTexture:Hide() end)
    end
end
function anim:OnShow() FrameUtil.RegisterFrameForEvents(self,events) end
function anim:OnHide() FrameUtil.UnregisterFrameForEvents(self,events) end
function anim:SetItemLocationCallback(fn) self.GetItemLocationCallback=fn end
function anim:GetItemLocation()
    if self.GetItemLocationCallback then return self.GetItemLocationCallback() end
    return nil
end
function anim:OnEvent(event,success,item)
    if event~=events[1] or not success or not item or not item:IsValid() then return end
    local loc=self:GetItemLocation()
    if loc and loc:IsValid() and loc:IsEqualTo(item) then
        self.gainEnchantEffect=GlobalFXDialogModelScene:AddEffect(175,self,self,nil,function() self.gainEnchantEffect=nil end)
        PlaySound(SOUNDKIT.ENCHANTMENT_ENCHANT_ANIMATION_START)
        self.AugmentBorderAnimTexture:Show()
        self.AugmentBorderAnim:Play()
    end
end
bind("EnchantingItemButtonAnimMixin",anim)
