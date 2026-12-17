-- Level 9. Blizzard_SharedXML/UIDropDownMenu.lua.
local st,installed,era=...
local function bind(name,fn)
    if st.generated[name] and _G[name]==st.generated[name] then
        _G[name]=fn
        st.generated[name],st.installedFrom[name]=nil,"fake_dropdowncontrols.lua"
        installed[#installed+1]=name
    end
end
local function child(f,key) return f[key] or _G[f:GetName()..key] end
local function row(level,id) return _G["DropDownList"..level.."Button"..id] end
bind("UIDropDownMenuDelegate_OnAttributeChanged",function(f,key,v)
    if key=="createframes" and v==true then
        UIDropDownMenu_CreateFrames(f:GetAttribute("createframes-level"),f:GetAttribute("createframes-index"))
    elseif key=="initmenu" then UIDROPDOWNMENU_INIT_MENU=v
    elseif key=="openmenu" then UIDROPDOWNMENU_OPEN_MENU=v end
end)
bind("UIDropDownMenu_AddSpace",function(level)
    UIDropDownMenu_AddButton({hasArrow=false,dist=0,isTitle=true,isUninteractable=true,notCheckable=true},level)
end)
bind("UIDropDownMenu_DisableButton",function(l,i) UIDropDownMenu_SetDropdownButtonEnabled(row(l,i),false) end)
bind("UIDropDownMenu_EnableButton",function(l,i) UIDropDownMenu_SetDropdownButtonEnabled(row(l,i),true) end)
bind("UIDropDownMenu_SetButtonNotClickable",function(l,i) row(l,i):SetDisabledFontObject(GameFontHighlightSmallLeft) end)
bind("UIDropDownMenu_SetButtonClickable",function(l,i) row(l,i):SetDisabledFontObject(GameFontDisableSmallLeft) end)
bind("UIDropDownMenu_SetButtonText",function(l,i,text,color)
    row(l,i):SetText(color and color..text.."|r" or text)
end)
bind("UIDropDownMenu_SetButtonWidth",function(f,width)
    child(f,"Button"):SetWidth(width=="TEXT" and child(f,"Text"):GetWidth() or width)
    f.noResize=1
end)
bind("UIDropDownMenu_IsEnabled",function(f) return not f.isDisabled end)
bind("UIDropDownMenu_SetDropDownEnabled",function(f,enabled,tip)
    for _,key in ipairs({"Label","Text","Icon"}) do
        local region=child(f,key)
        if region then
            local color=key=="Label" and NORMAL_FONT_COLOR or HIGHLIGHT_FONT_COLOR
            region:SetVertexColor((enabled and color or GRAY_FONT_COLOR):GetRGB())
        end
    end
    local b=child(f,"Button")
    if b then
        b:SetEnabled(enabled)
        if not era and b:GetMotionScriptsWhileDisabled() then
            b:SetMotionScriptsWhileDisabled(false)
            b:SetScript("OnEnter",nil)
            b:SetScript("OnLeave",nil)
        end
        if not era and not enabled and tip then
            b:SetMotionScriptsWhileDisabled(true)
            b:SetScript("OnEnter",function()
                GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
                GameTooltip_AddErrorLine(GameTooltip,tip)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave",GameTooltip_Hide)
        end
    end
    f.isDisabled=not enabled and 1 or nil
end)
bind("UIDropDownMenu_SetIconImage",function(icon,texture,info)
    icon:SetTexture(texture)
    if info.tCoordLeft then icon:SetTexCoord(info.tCoordLeft,info.tCoordRight,info.tCoordTop,info.tCoordBottom)
    else icon:SetTexCoord(0,1,0,1) end
    icon:SetSize(info.tSizeX or 16,info.tSizeY or 16)
    icon:Show()
end)
bind("UIDropDownMenu_RegisterCustomFrame",function(list,f)
    list.customFrames=list.customFrames or {}
    table.insert(list.customFrames,f)
end)
bind("UIDropDownMenu_CheckAddCustomFrame",function(list,b,info)
    local f=info.customFrame
    b.customFrame=f
    if f then
        f:SetOwningButton(b)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT",b,"TOPLEFT",0,0)
        f:Show()
        UIDropDownMenu_RegisterCustomFrame(list,f)
    end
end)
bind("UIDropDownMenu_GetButtonWidth",function(b)
    local min=b.minWidth or 0
    if b.customFrame and b.customFrame:IsShown() then return math.max(min,b.customFrame:GetPreferredEntryWidth()) end
    if not b:IsShown() then return 0 end
    local icon,text=_G[b:GetName().."Icon"],_G[b:GetName().."NormalText"]
    local width
    if b.iconOnly and icon then width=icon:GetWidth()
    elseif text and text:GetText() then
        width=text:GetWidth()+40+(b.icon and 10 or 0)
        if era and b.classicChecks then width=width+(UIDROPDOWNMENU_CLASSIC_CHECK_PADDING or 4) end
    else return min end
    if b.hasArrow or b.hasColorSwatch then width=width+10 end
    if b.notCheckable then width=width-30 end
    if not era and b.showNewLabel then width=width+b.NewFeature.Label:GetUnboundedStringWidth() end
    return math.max(min,width+(b.padding or 0))
end)
bind("UIDropDownMenu_GetMaxButtonWidth",function(list)
    local width=0
    for i=1,list.numButtons do width=math.max(width,UIDropDownMenu_GetButtonWidth(_G[list:GetName().."Button"..i])) end
    return width
end)
bind("UIDropDownMenu_RefreshDropDownSize",function(list)
    list.maxWidth=UIDropDownMenu_GetMaxButtonWidth(list)
    list:SetWidth(list.maxWidth+25)
    for i=1,UIDROPDOWNMENU_MAXBUTTONS do
        local icon=_G[list:GetName().."Button"..i.."Icon"]
        if icon.tFitDropDownSizeX then icon:SetWidth(list.maxWidth-5) end
    end
end)
bind("UIDropDownMenu_RefreshAll",function(f,useValue)
    for i=UIDROPDOWNMENU_MENU_LEVEL,2,-1 do
        if _G["DropDownList"..i]:IsShown() then UIDropDownMenu_Refresh(f,nil,i) end
    end
    UIDropDownMenu_Refresh(f,useValue,1)
end)
bind("UIDropDownMenu_OnUpdate",function(list,elapsed)
    if list.shouldRefresh then
        UIDropDownMenu_RefreshDropDownSize(list)
        list.shouldRefresh=false
    end
    if era and list.showTimer and list.isCounting then
        if list.showTimer<0 then
            list:Hide()
            list.showTimer,list.isCounting=nil,nil
        else list.showTimer=list.showTimer-elapsed end
    end
end)
local function clear(list)
    if not list.customFrames then return end
    for _,f in ipairs(list.customFrames) do f:Hide() end
    list.customFrames=nil
end
bind("HideDropDownMenu",function(level) _G["DropDownList"..level]:Hide() end)
bind("UIDropDownMenu_OnHide",function(list)
    local id=list:GetID()
    if list.onHide then list.onHide(id+1) list.onHide=nil end
    if list.baseFrameStrata then list:SetFrameStrata(list.baseFrameStrata) list.baseFrameStrata=nil end
    CloseDropDownMenus(id+1)
    if OPEN_DROPDOWNMENUS then OPEN_DROPDOWNMENUS[id]=nil end
    if id==1 then UIDROPDOWNMENU_OPEN_MENU=nil end
    if era then clear(list) else
        UIDropDownMenu_ClearCustomFrames(list)
        EventRegistry:TriggerEvent("UIDropDownMenu.Hide")
    end
end)
bind("UIDropDownMenuButton_GetChecked",function(b) return _G[b:GetName().."Check"]:IsShown() end)
bind("UIDropDownMenuButton_GetName",function(b) return _G[b:GetName().."NormalText"]:GetText() end)
bind("UIDropDownMenuButton_OpenColorPicker",function(self,b)
    CloseMenus()
    b=b or self
    UIDROPDOWNMENU_MENU_VALUE=b.value
    ColorPickerFrame:SetupColorPickerAndShow(b)
end)
bind("UIDropDownMenuButton_OnClick",function(b,mouse)
    local checked=b.checked
    if type(checked)=="function" then checked=checked(b) end
    if not b.keepShownOnClick then b:GetParent():Hide()
    elseif not b.notCheckable then
        checked=not checked
        _G[b:GetName().."Check"]:SetShown(checked)
        _G[b:GetName().."UnCheck"]:SetShown(not checked)
    end
    if type(b.checked)~="function" then b.checked=checked end
    if not b.func then return end
    local sound=not b.noClickSound
    if era then b.func(b,b.arg1,b.arg2,checked) else b.func(b,b.arg1,b.arg2,checked,mouse) end
    if sound then PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON) end
end)

local function tooltip(b,disabled)
    if not b.tooltipOnButton then
        if era then GameTooltip_AddNewbieTip(b,b.tooltipTitle,1,1,1,b.tooltipText,1) end
        return
    end
    local tip=GetAppropriateTooltip()
    tip:SetOwner(b,not era and not disabled and b.tooltipAnchor or "ANCHOR_RIGHT")
    local lines=era and GameTooltip or tip
    GameTooltip_SetTitle(lines,b.tooltipTitle)
    if (disabled or not era) and b.tooltipInstruction then GameTooltip_AddInstructionLine(lines,b.tooltipInstruction) end
    if b.tooltipText then GameTooltip_AddNormalLine(lines,b.tooltipText,true) end
    if (disabled or not era) and b.tooltipWarning then GameTooltip_AddColoredLine(lines,b.tooltipWarning,RED_FONT_COLOR,true) end
    if not era and b.tooltipBackdropStyle then SharedTooltip_SetBackdropStyle(tip,b.tooltipBackdropStyle) end
    tip:Show()
end
bind("UIDropDownMenuButtonInvisibleButton_OnEnter",function(self)
    local b=self:GetParent()
    if era then UIDropDownMenu_StopCounting(b:GetParent()) end
    CloseDropDownMenus(b:GetParent():GetID()+1)
    if b.tooltipTitle and b.tooltipWhileDisabled then tooltip(b,true) end
end)
bind("UIDropDownMenuButtonInvisibleButton_OnLeave",function(self)
    if era then UIDropDownMenu_StartCounting(self:GetParent():GetParent()) end
    GetAppropriateTooltip():Hide()
end)
bind("UIDropDownMenuButton_OnEnter",function(b)
    local level=b:GetParent():GetID()+1
    if b.hasArrow then
        local list=_G["DropDownList"..level]
        if not list or not list:IsShown() or select(2,list:GetPoint(1))~=b then
            if era then ToggleDropDownMenu(level,b.value,nil,nil,nil,nil,b.menuList,b)
            else ToggleDropDownMenu(level,b.value,nil,nil,nil,nil,b.menuList,b,nil,b.menuListDisplayMode) end
        end
    else CloseDropDownMenus(level) end
    b.Highlight:Show()
    if era then UIDropDownMenu_StopCounting(b:GetParent()) end
    if b.tooltipTitle and not b.noTooltipWhileEnabled and (era or not UIDropDownMenuButton_ShouldShowIconTooltip(b)) then
        tooltip(b,false)
    end
    if b.mouseOverIcon~=nil then b.Icon:SetTexture(b.mouseOverIcon) b.Icon:Show() end
    if not era then
        GetValueOrCallFunction(b,"funcOnEnter",b)
        b.NewFeature:Hide()
    end
end)
bind("UIDropDownMenuButton_OnLeave",function(b)
    b.Highlight:Hide()
    if era then UIDropDownMenu_StartCounting(b:GetParent()) end
    GetAppropriateTooltip():Hide()
    if b.mouseOverIcon~=nil then
        if b.icon~=nil then b.Icon:SetTexture(b.icon) else b.Icon:Hide() end
    end
    if not era then GetValueOrCallFunction(b,"funcOnLeave",b) end
end)
if era then
    bind("UIDropDownMenu_StartCounting",function(f)
        while f.parent do f=f.parent end
        f.showTimer,f.isCounting=UIDROPDOWNMENU_SHOW_TIME or 2,1
    end)
    bind("UIDropDownMenu_StopCounting",function(f)
        while f.parent do f=f.parent end
        f.isCounting=nil
    end)
    return
end
bind("UIDropDownMenu_ClearCustomFrames",clear)
bind("UIDropDownMenu_MatchTextWidth",function(f,min,max)
    local width=child(f,"Text"):GetUnboundedStringWidth()+(UIDROPDOWNMENU_DEFAULT_WIDTH_PADDING or 25)
    if min or max then width=Clamp(width,min or width,max or width) end
    UIDropDownMenu_SetWidth(f,width)
end)
bind("UIDropDownMenu_HandleGlobalMouseEvent",function(button,event)
    if event~="GLOBAL_MOUSE_DOWN" or (button~="LeftButton" and button~="RightButton") then return end
    for i=1,UIDROPDOWNMENU_MAXLEVELS do
        local list=_G["DropDownList"..i]
        if list:IsShown() and list:IsMouseOver() then return end
    end
    CloseDropDownMenus()
end)
bind("UIDropDownMenu_OnShow",function(list)
    if list.onShow then list.onShow() list.onShow=nil end
    if not list.noResize then
        for i=1,UIDROPDOWNMENU_MAXBUTTONS do _G[list:GetName().."Button"..i]:SetWidth(list.maxWidth) end
        list:SetWidth(list.maxWidth+25)
    end
    if list:GetID()>1 then list.parent=_G["DropDownList"..(list:GetID()-1)] end
    EventRegistry:TriggerEvent("UIDropDownMenu.Show",list)
end)
bind("UIDropDownMenuButton_ShouldShowIconTooltip",function(b)
    if b.Icon and (b.iconTooltipTitle or b.iconTooltipText) and (b.icon or b.mouseOverIcon) then
        return b.Icon:IsMouseMotionFocus()
    end
    return false
end)
bind("UIDropDownMenuButtonIcon_OnEnter",function(icon)
    local b=icon:GetParent()
    if not b then return end
    if UIDropDownMenuButton_ShouldShowIconTooltip(b) then
        local tip=GetAppropriateTooltip()
        tip:SetOwner(b,"ANCHOR_RIGHT")
        if b.iconTooltipTitle then GameTooltip_SetTitle(tip,b.iconTooltipTitle) end
        if b.iconTooltipText then GameTooltip_AddNormalLine(tip,b.iconTooltipText,true) end
        if b.iconTooltipBackdropStyle then SharedTooltip_SetBackdropStyle(tip,b.iconTooltipBackdropStyle) end
        tip:Show()
    end
    UIDropDownMenuButton_OnEnter(b)
end)
bind("UIDropDownMenuButtonIcon_OnLeave",function(icon)
    if icon:GetParent() then UIDropDownMenuButton_OnLeave(icon:GetParent()) end
end)
