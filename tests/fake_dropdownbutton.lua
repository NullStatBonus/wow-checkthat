-- Blizzard_Menu/DropdownButton.lua and DropdownButton.xml. The packaged
-- menu manager and intrinsic widget share the same description objects.
local st, installed, era = ...
local widget = st.frames.widgets9 and st.frames.widgets9.dropdownbutton
if not widget or not rawget(_G, "DropdownButtonMixin") then return end
local function bind(name, methods)
    for key, fn in pairs(methods) do
        local path = name .. "." .. key
        if st.generated[path] and _G[name][key] == st.generated[path] then
            _G[name][key] = fn
            st.generated[path], st.installedFrom[path] = nil, "fake_dropdownbutton.lua"
            installed[#installed + 1] = path
        end
    end
end

local D = {
    GetMenuDescription = widget.GetMenuDescription, HasElements = widget.HasElements,
    ClearMenuState = widget.ClearMenuState, IsMenuOpen = widget.IsMenuOpen,
}
function D:OnLoad_Intrinsic()
    -- Use the intrinsic registry's lazy OnLoad, including when optional
    -- Blizzard UI source supplies a different global CallbackRegistryMixin.
    self:GetCallbackTables()
    self:EnableMouseWheel(false)
    self:RegisterForMouse("LeftButtonDown", "LeftButtonUp")
    self.onMenuClosedCallback = function(menu, reason)
        self.menu = nil
        self:OnMenuClosed(menu, reason)
    end
    self:SetMenuAnchor(AnchorUtil.CreateAnchor(self.menuPoint, self, self.menuRelativePoint, self.menuPointX, self.menuPointY))
end
function D:OnEnter_Intrinsic()
    if self.canOpenOnEnter then self:OpenMenu() end
end
function D:OnMouseDown_Intrinsic()
    if not IsShiftKeyDown() then self:SetMenuOpen(not self:IsMenuOpen()) end
end
function D:OnMouseWheel_Intrinsic(delta)
    if self.mouseWheelDisabledThisFrame or not self:IsEnabled() then return end
    self.mouseWheelDisabledThisFrame = true
    self:SetScript("OnUpdate", function()
        self.mouseWheelDisabledThisFrame = false
        self:SetScript("OnUpdate", nil)
    end)
    self:Rotate(delta < 0)
end
function D:SetMenuAnchor(anchor) self.menuAnchor = anchor end
function D:HandlesGlobalMouseEvent(button, event)
    return button == "LeftButton" and event == "GLOBAL_MOUSE_DOWN"
end
function D:HasStickyFocus() return self:IsMouseOver() or (self.menu and self.menu:IsMouseOver()) end
function D:OpenMenu()
    if not self:IsEnabled() or self:IsMenuOpen() then return end
    self:GenerateMenu()
    if not self.menuDescription then return end
    self.menu = Menu.GetManager():OpenMenu(self, self.menuDescription, self.menuAnchor)
    if self.menu then
        self.menu:SetClosedCallback(self.onMenuClosedCallback)
        self:OnMenuOpened(self.menu)
    end
    return self.menuDescription -- Existing harness callers use the generated root.
end
function D:CloseMenu()
    if self.menu then self.menu:Close(); self.menu = nil end
    self:SignalUpdate()
end
function D:SetMenuOpen(open)
    if open then self:OpenMenu() else self:CloseMenu() end
end
function D:CreateRootDescription(mixin) return MenuUtil.CreateRootMenuDescription(mixin) end
function D:CreateDefaultRootMenuDescription()
    return self:CreateRootDescription(self.menuMixin or MenuVariants.GetDefaultMenuMixin())
end
function D:RegisterMenu(root)
    assert(type(root) == "table")
    self.menuDescription = root
    root:AddMenuResponseCallback(function(menu, desc) self:OnMenuResponse(menu, desc) end)
    root:AddMenuChangedCallback(function() self:OnMenuChanged() end)
    if (root:GetMinimumWidth() or 0) == 0 then root:SetMinimumWidth(self:GetWidth()) end
    if self.menu then self.menu:SetMenuDescription(root) end
    securecallfunction(self.OnMenuAssigned, self)
end
function D:GenerateMenu()
    if not self.menuGenerator then return end
    local root = self:CreateDefaultRootMenuDescription()
    securecallfunction(Menu.PopulateDescription, self.menuGenerator, self, root)
    self:RegisterMenu(root)
end
function D:CollectSelectionData()
    local root, prev, following, selected = self:GetMenuDescription(), nil, nil, {}
    if root then
        local found = false
        MenuUtil.TraverseMenu(root, function(desc)
            if desc:IsSelectionIgnored() then return end
            local current = desc:IsSelected()
            if current then selected[#selected + 1] = desc end
            if desc:IsRadio() then
                if current then found = true
                elseif not found and desc:CanSelect() then prev = desc
                elseif found and not following and desc:CanSelect() then following = desc end
            end
        end)
    end
    return prev, following, selected
end
function D:GetSelectionData()
    -- Both clients index the first result of CollectSelectionData.
    local data = self:CollectSelectionData()
    return data and data[1] or nil
end
function D:SignalUpdate()
    local prev, following, selected = self:CollectSelectionData()
    self:TriggerEvent(DropdownButtonMixin.Event.OnUpdate, prev, following, selected)
    self:UpdateSelections(selected)
end
function D:UpdateSelections(selected) self:UpdateToMenuSelections(self:GetMenuDescription(), selected) end
function D:UpdateToMenuSelections() end
st.clientHooks["DropdownButtonMixin.UpdateToMenuSelections"] = true
function D:Update() self:SignalUpdate() end
D.OnMenuAssigned, D.OnMenuChanged = D.Update, D.Update
function D:OnMenuResponse()
    if self.shouldRegenerateOnResponse then self:GenerateMenu() else self:SignalUpdate() end
end
function D:EnableRegenerateOnResponse() self.shouldRegenerateOnResponse = true end
function D:HasAnyRadioDescriptions()
    return MenuUtil.TraverseMenu(self:GetMenuDescription(), function(desc) return desc:IsRadio() end)
end
if not era then
    function D:HasOnlyRadioDescriptions()
        local radio = false
        local checkbox = MenuUtil.TraverseMenu(self:GetMenuDescription(), function(desc)
            if desc:IsCheckbox() then return true end
            if desc:IsRadio() then radio = true end
        end)
        return radio and not checkbox
    end
end
-- Keep the runner's index/text and numeric rotation shortcuts alongside the
-- client methods, which take a description and a direction respectively.
local pick, rotate = widget.Pick, widget.Rotate
function D:Pick(desc, context, button)
    if type(desc) == "number" or type(desc) == "string" then return pick(self, desc) end
    if not desc or not desc:Pick(context, button) then return false end
    self:UpdateToMenuSelections(self:GetMenuDescription())
    return true
end
function D:Increment()
    local _, following = self:CollectSelectionData()
    self:Pick(following, MenuInputContext.MouseWheel)
end
function D:Decrement()
    local prev = self:CollectSelectionData()
    self:Pick(prev, MenuInputContext.MouseWheel)
end
function D:Rotate(forward)
    if type(forward) == "number" then return rotate(self, forward) end
    if forward then self:Increment() else self:Decrement() end
end
bind("DropdownButtonMixin", D)
for key, fn in pairs(D) do widget[key] = fn end

function st.setupDropdownButton(button)
    button.menuPoint, button.menuRelativePoint = "TOPLEFT", "BOTTOMLEFT"
    button.menuPointX, button.menuPointY = 0, 0
    button.Event = DropdownButtonMixin.Event
    for _, event in ipairs({"OnEnter", "OnMouseDown", "OnMouseWheel"}) do
        button:SetScript(event, button[event .. "_Intrinsic"])
    end
    button:OnLoad_Intrinsic()
end

local proxy = {HandlesGlobalMouseEvent = D.HandlesGlobalMouseEvent}
function proxy:GetRouteSibling() return self:GetParent()[self.routeToSibling] end
function proxy:RouteScript(event, ...)
    local button = self:GetRouteSibling()
    button:GetScript(event)(button, ...)
end
function proxy:OnEnter(...) self:RouteScript("OnEnter", ...) end
function proxy:OnLeave(...) self:RouteScript("OnLeave", ...) end
function proxy:OnMouseDown(...) DropdownButtonMixin.OnMouseDown_Intrinsic(self:GetRouteSibling(), select(2, ...)) end
bind("DropdownButtonProxyMixin", proxy)
