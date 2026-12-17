-- Blizzard_UIWidgets/Blizzard_UIWidgetTemplate*.lua, shared by both clients.
local st,installed=...
if not UIWidgetBaseItemTemplateMixin then return end
local function bind(name,methods)
    local target=rawget(_G,name)
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_widgetrows.lua"
            installed[#installed+1]=path
        end
    end
end
local base,tip=UIWidgetBaseTemplateMixin,UIWidgetTemplateTooltipFrameMixin
local item,display={},{}
local sizes=Enum.WidgetIconSizeType
local pixels={[sizes.Small]=24,[sizes.Medium]=30,[sizes.Large]=36,[sizes.Standard]=28}
local count=0
function item:ShowEmbeddedTooltip(id)
    if not self.Tooltip then
        count=count+1
        self.Tooltip=CreateFrame("GameTooltip","UIWidgetBaseItemEmbeddedTooltip"..count,self,"UIWidgetBaseItemEmbeddedTooltipTemplate")
    else
        self.Tooltip:SetScript("OnTooltipCleared",nil)
    end
    local t=self.Tooltip
    local function refresh()
        t:SetOwner(self,"ANCHOR_NONE")
        t:SetPadding(-10,-10,-10,-10)
        t:SetItemByID(id)
        t:SetPoint("TOPLEFT",self.Icon,"TOPRIGHT",10,0)
    end
    refresh()
    t:SetScript("OnTooltipCleared",refresh)
    t:Show()
end
function item:HideEmbeddedTooltip()
    if self.Tooltip then
        self.Tooltip:SetScript("OnTooltipCleared",nil)
        self.Tooltip:Hide()
    end
end
function item:SetDisplayColor()
    SetItemButtonQuality(self,self.quality,self.itemID)
    local c=ColorManager.GetColorDataForItemQuality(self.quality)
    if c then self.ItemName:SetTextColor(c.r,c.g,c.b) end
end
function item:OnEnter()
    if self.tooltip then return tip.OnEnter(self) end
    self:SetTooltipOwner()
    EmbeddedItemTooltip:SetItemByID(self.itemID)
    EmbeddedItemTooltip:Show()
end
function item:SetMouse(disable)
    self:EnableMouse(self.tooltipEnabled and not disable)
    self:SetMouseClickEnabled(false)
end
function item:OnReset()
    self:HideEmbeddedTooltip()
    EventRegistry:UnregisterCallback("ColorManager.OnColorDataUpdated",self)
end
function item:Setup(container,i,size,loc)
    tip.Setup(self,container,loc)
    self.itemID,self.tooltipEnabled=i.itemID,i.tooltipEnabled
    local name,_,quality,_,_,_,_,_,_,texture=C_Item.GetItemInfo(i.itemID)
    self.quality=quality
    local n=pixels[i.iconSizeType]
    for _,key in ipairs({"Icon","IconBorder","IconOverlay","IconOverlay2"}) do self[key]:SetSize(n,n) end
    self.EarnedCheck:SetSize(n/2,n/2)
    self.EarnedCheck:SetShown(i.showAsEarned)
    self.Count:SetFontObject(n<30 and "NumberFontNormalSmall" or "NumberFontNormal")
    self.Icon:SetTexture(texture)
    SetItemButtonCount(self,i.stackCount or 1)
    self:SetDisplayColor()
    local styles,style=Enum.ItemDisplayTextDisplayStyle,i.textDisplayStyle
    local left=Enum.WidgetTextHorizontalAlignmentType.Left
    local w,h
    if style==styles.WorldQuestReward then
        self.ItemName:Hide()
        self.InfoText:Hide()
        self.NameFrame:Hide()
        self:ShowEmbeddedTooltip(i.itemID)
        w,h=n+self.Tooltip:GetWidth()+10,math.max(n,self.Tooltip:GetHeight())
    else
        self:HideEmbeddedTooltip()
        local choice=style==styles.PlayerChoiceReward
        local centered=style==styles.ItemNameOnlyCentered
        local width=math.max(size-n-10,0)
        self.ItemName:ClearAllPoints()
        if choice then
            local frameWidth=math.max(100,math.min(209,size>0 and size-n-2 or 209))
            self.NameFrame:SetSize(frameWidth,n)
            self.NameFrame:Show()
            self.ItemName:SetPoint("TOPLEFT",self.NameFrame,"TOPLEFT",4,-2)
            self.ItemName:SetPoint("BOTTOMRIGHT",self.NameFrame,"BOTTOMRIGHT",-4,2)
            w,h=n+frameWidth+2,n
        else
            self.NameFrame:Hide()
            self.ItemName:SetPoint("TOPLEFT",self.Icon,"TOPRIGHT",10,0)
            self.ItemName:SetSize(width,centered and n or 0)
        end
        local color=i.itemNameCustomColorOverrideState==Enum.UIWidgetOverrideState.Active and i.itemNameCustomColor or nil
        self.ItemName:Setup(i.overrideItemName or name,i.itemNameTextFontType,i.itemNameTextSizeType,color,left)
        self.ItemName:Show()
        if not choice and not centered and i.infoText then
            self.InfoText:SetSize(width,0)
            self.InfoText:Setup(i.infoText,i.infoTextFontType,i.infoTextSizeType,i.infoTextEnabledState,left)
            self.InfoText:Show()
            w,h=n+self.InfoText:GetWidth()+10,math.max(n,self.ItemName:GetHeight()+self.InfoText:GetHeight()+2)
        else
            self.InfoText:Hide()
            if not choice then w,h=n+self.ItemName:GetWidth()+10,centered and n or math.max(n,self.ItemName:GetHeight()) end
        end
    end
    self:SetTooltip(i.overrideTooltip)
    self:SetWidth(w)
    self:SetHeight(h)
    EventRegistry:RegisterCallback("ColorManager.OnColorDataUpdated",self.SetDisplayColor,self)
end
function display:Setup(w,container)
    if self.continuableContainer then self.continuableContainer:Cancel() end
    self.continuableContainer=ContinuableContainer:Create()
    self:SetSize(1,1)
    self.continuableContainer:AddContinuable(Item:CreateFromItemID(w.itemInfo.itemID))
    self.continuableContainer:ContinueOnLoad(function()
        base.Setup(self,w,container)
        self.Item:Setup(container,w.itemInfo,w.widgetSizeSetting,w.tooltipLoc)
        self:SetWidth(self.Item:GetWidth())
        self:SetHeight(self.Item:GetHeight())
        container:MarkDirtyLayout()
    end)
end
function display:OnReset()
    self.Item:OnReset()
    base.OnReset(self)
    if self.continuableContainer then self.continuableContainer:Cancel() end
end
bind("UIWidgetBaseItemTemplateMixin",item)
bind("UIWidgetTemplateItemDisplayMixin",display)

local spell,child={},{}
local c=Enum.SpellDisplayBorderColor
local pips={[c.White]=1,[c.Green]=2,[c.Blue]=3,[c.Purple]=4,[c.Orange]=5}
local function loot(unit) return unit and C_WorldLootObject.IsWorldLootObject(unit) end
function spell:OnLoad()
    base.OnLoad(self)
    self.rarityPipPool=CreateTexturePool(self,"OVERLAY",7,"RarityPipTemplate")
end
function spell:UpdateRarityPips(info)
    self.rarityPipPool:ReleaseAll()
    self.RarityPipBackground:Hide()
    if not loot(self.attachedUnit) or info.iconDisplayType~=Enum.SpellDisplayIconDisplayType.Buff then return end
    local last
    for i=1,pips[info.borderColor] or 0 do
        local pip=self.rarityPipPool:Acquire()
        pip:SetPoint("LEFT",last or self.RarityPipBackground,last and "RIGHT" or "LEFT",3,last and 0 or -1)
        pip:Show()
        last=pip
    end
    if last then self.RarityPipBackground:Show() end
end
function spell:Setup(w,container)
    self.hadSpellID,self.attachedUnit=false,container.attachedUnit
    base.Setup(self,w,container)
    self.Spell:Setup(container,w.spellInfo,w.widgetSizeSetting,w.textureKit,w.tooltipLoc)
    self:SetWidth(self.Spell:GetWidth())
    self:SetHeight(self.Spell:GetHeight()+2)
    self.hadSpellID=w.spellInfo.spellID~=0
    self:UpdateRarityPips(w.spellInfo)
    if loot(self.attachedUnit) then
        self:EnableMouse(true)
        self:SetMouseClickEnabled(true)
        self:SetScript("OnMouseDown",self.OnMouseDown)
        self.widgetInfo,self.displayedWorldLootObject=w,self.attachedUnit
        EventRegistry:TriggerEvent("WorldLootObject.ObjectShown",self.attachedUnit,self)
    end
end
function spell:OnReset()
    if self.displayedWorldLootObject then
        EventRegistry:TriggerEvent("WorldLootObject.ObjectHidden",self.displayedWorldLootObject,self)
        self.widgetInfo,self.displayedWorldLootObject=nil,nil
        self:SetScript("OnMouseDown",nil)
    end
    base.OnReset(self)
    self.Spell:OnReset()
end
function spell:SetFontStringColor(color) self.Spell:SetOverrideNormalFontColor(color) end
function spell:OnUpdate()
    if not self.widgetID or self.hadSpellID==true then return end
    C_UIWidgetManager.SetProcessingUnit(self.attachedUnit)
    local w=C_UIWidgetManager.GetSpellDisplayVisualizationInfo(self.widgetID)
    if w.spellInfo.spellID~=0 then
        self.Spell:Setup(w,w.spellInfo,w.widgetSizeSetting,w.textureKit,w.tooltipLoc)
        self.hadSpellID=true
    end
end
function spell:OnMouseDown(button)
    if loot(self.attachedUnit) then C_WorldLootObject.OnWorldLootObjectClick(self.attachedUnit,button~="RightButton") end
end
function child:OnUpdate(dt)
    UIWidgetBaseSpellTemplateMixin.OnUpdate(self,dt)
    self:UpdateCursor()
end
function child:OnEnter()
    UIWidgetBaseSpellTemplateMixin.OnEnter(self)
    self:UpdateCursor()
    self:SetScript("OnUpdate",self.OnUpdate)
end
function child:OnLeave()
    UIWidgetBaseSpellTemplateMixin.OnLeave(self)
    if loot(self:GetParent().attachedUnit) then ResetCursor() end
    self:SetScript("OnUpdate",nil)
end
function child:ShouldContinueOnUpdate() return UIWidgetBaseSpellTemplateMixin.ShouldContinueOnUpdate(self) or self:IsMouseOver() end
function child:UpdateCursor()
    local unit=self:GetParent().attachedUnit
    if loot(unit) then SetCursor(C_WorldLootObject.IsWorldLootObjectInRange(unit) and "BUY_CURSOR" or "BUY_ERROR_CURSOR") end
end
bind("UIWidgetTemplateSpellDisplayMixin",spell)
bind("UIWidgetTemplateSpellDisplaySpellMixin",child)

local function updateText(widget,apply,kind,text)
    if widget.updateAnimCancelCallback then
        widget.updateAnimCancelCallback()
        widget.updateAnimCancelCallback=nil
    end
    local changed=not widget.previousText or widget.previousText~=text
    local number=kind==Enum.UIWidgetUpdateAnimType.FlashAndAnimateNumber
    if changed and (number or kind==Enum.UIWidgetUpdateAnimType.Flash) and widget.Flash then widget.Flash:Play() end
    widget.previousText=text
    apply(text)
    if changed and number then
        -- Blizzard collects the numeric starting values after assigning previousText.
        local values={}
        for n in (widget.previousText or ""):gmatch("%d+") do values[#values+1]=tonumber(n) end
        local function tick(_,elapsed,duration)
            local i=0
            widget.previousText=text:gsub("%d+",function(n)
                i=i+1
                local start=values[i] or 0
                return start+math.ceil((tonumber(n)-start)*(elapsed/duration))
            end)
            apply(widget.previousText)
        end
        widget.updateAnimCancelCallback=ScriptAnimationUtil.StartScriptAnimationGeneric(widget,tick,1)
    end
end
bind("WidgetUtil",{UpdateTextWithAnimation=updateText})
local texture,single,row={},{},{}
local t=Enum.UIWidgetTextureAndTextSizeType
local fonts={[t.Small]="GameFontNormal",[t.Medium]="GameFontNormalLarge",[t.Large]="GameFontNormalHuge2",
    [t.Huge]="GameFontNormalHuge4",[t.Standard]="GameFontNormalMed3",[t.Medium2]="SystemFont_Shadow_Huge1_Outline"}
function texture:OnLoad() tip.OnLoad(self) end
function texture:Setup(container,text,tooltip,bg,fg,size,index,loc,format,anim)
    tip.Setup(self,container,loc)
    self.layoutIndex=index
    local function pattern(kit)
        if index and kit and C_Texture.GetAtlasInfo(GetFinalNameFromTextureKit("%s_"..index,kit)) then return "%s_"..index end
        return "%s"
    end
    local back,front=pattern(bg),pattern(fg)
    self.Text:SetFontObject(fonts[size] or fonts[t.Medium])
    WidgetUtil.UpdateTextWithAnimation(self,function(value)
        local final=WidgetUtil.FormatTextByType(value,format)
        self.Text:SetText(final)
        self:MarkDirty()
    end,anim,text)
    self:SetTooltip(tooltip)
    SetupTextureKitOnFrame(bg,self.Background,back,TextureKitConstants.SetVisibility,TextureKitConstants.UseAtlasSize)
    SetupTextureKitOnFrame(fg,self.Foreground,front,TextureKitConstants.SetVisibility,TextureKitConstants.UseAtlasSize)
    self:MarkDirty()
end
function single:OnLoad()
    base.OnLoad(self)
    UIWidgetBaseTextureAndTextTemplateMixin.OnLoad(self)
end
function single:Setup(w,container)
    base.Setup(self,w,container)
    UIWidgetBaseTextureAndTextTemplateMixin.Setup(self,container,w.text,w.tooltip,w.frameTextureKit,w.textureKit,
        w.textSizeType,nil,w.tooltipLoc,w.textFormatType,w.updateAnimType)
end
function row:OnLoad()
    base.OnLoad(self)
    self.entryPool=CreateFramePool("FRAME",self,"UIWidgetBaseTextureAndTextTemplate")
    self.animationPools=CreateFramePoolCollection()
end
local gems={template="TorghastGemsAnimationTemplate",animationDelayModifier=.5,effectDelay=.25}
function row:Setup(w,container)
    base.Setup(self,w,container)
    self.entryPool:ReleaseAll()
    self.animationPools:ReleaseAll()
    self.spacing=w.widgetSizeSetting>0 and w.widgetSizeSetting or 10
    self.fixedWidth=w.fixedWidth
    self.childLayoutDirection=w.groupAlignment==Enum.UIWidgetHorizontalDirection.LeftToRight and "leftToRight" or "rightToLeft"
    self.animationInfo=w.frameTextureKit=="jailerstower-score-gem-icon" and gems or nil
    local shown,animate={},{}
    for i,v in ipairs(w.entries) do
        local entry=self.entryPool:Acquire()
        entry:Setup(container,v.text,v.tooltip,w.frameTextureKit,w.textureKit,w.textSizeType,i,w.tooltipLoc)
        if self.animationInfo then
            if not self.lastShownEntries[i] then animate[#animate+1]=entry end
        else
            entry:SetAlpha(1)
        end
        entry:Show()
        shown[i]=true
    end
    self.lastShownEntries=shown
    if #w.entries==0 then
        local dummy=self.entryPool:Acquire()
        dummy:Setup(container,"","",w.frameTextureKit,w.textureKit,w.textSizeType,1)
        dummy:Show()
        dummy:SetAlpha(0)
    end
    self:Layout()
    if self.animationInfo then self:PlayAnimations(w,animate) end
end
function row:PlayAnimations(w,entries)
    for i,entry in ipairs(entries) do
        entry:SetAlpha(0)
        self:PlayAnimOnEntryFrame(w,entry,i)
    end
end
function row:PlayAnimOnEntryFrame(w,entry,i)
    if not self.animationInfo then return end
    local pool=self.animationPools:GetOrCreatePool("FRAME",self,self.animationInfo.template)
    if not pool or entry.animationFrame then return end
    local frame=pool:Acquire()
    entry.animationFrame=frame
    frame:SetPoint("CENTER",entry)
    frame:SetFrameLevel(entry:GetFrameLevel()+1)
    frame:Reset()
    frame:Show()
    entry.animTimer=C_Timer.NewTimer(i*self.animationInfo.animationDelayModifier,function()
        entry.animationFrame:Play()
        entry.animTimer=C_Timer.NewTimer(self.animationInfo.effectDelay,function()
            self:ApplyEffectToFrame(w,self.widgetContainer,entry)
            entry:SetAlpha(1)
            entry.animationFrame=nil
        end)
    end)
end
function row:ApplyEffects(w)
    if not self.animationInfo then base.ApplyEffects(self,w) end
end
function row:ClearAllAnimations()
    for entry in self.entryPool:EnumerateActive() do
        if entry.animTimer then entry.animTimer:Cancel() end
        if entry.animationFrame then
            entry.animationFrame:Reset()
            entry.animationFrame=nil
        end
    end
    self.animationPools:ReleaseAll()
    self.lastShownEntries={}
end
function row:OnReset()
    base.OnReset(self)
    self:ClearAllAnimations()
    self.entryPool:ReleaseAll()
    self.animationInfo,self.fixedWidth=nil,nil
end
bind("UIWidgetBaseTextureAndTextTemplateMixin",texture)
bind("UIWidgetTemplateTextureAndTextMixin",single)
bind("UIWidgetTemplateTextureAndTextRowMixin",row)
