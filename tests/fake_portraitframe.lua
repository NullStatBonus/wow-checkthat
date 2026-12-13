-- Blizzard_SharedXML/PortraitFrame.lua on Era and Forever.
local st,installed,era=...
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_portraitframe.lua"
            installed[#installed+1]=path
        end
    end
end

local title={}
function title:GetTitleText() return self.TitleContainer.TitleText end
function title:SetTitle(text) self:GetTitleText():SetText(text) end
function title:SetTitleFormatted(fmt,...) self:GetTitleText():SetFormattedText(fmt,...) end
function title:SetTitleColor(color) self:GetTitleText():SetTextColor(color:GetRGBA()) end
function title:SetTitleMaxLinesAndHeight(lines,height)
    self:GetTitleText():SetMaxLines(lines)
    self:GetTitleText():SetHeight(height)
end
function title:SetTitleOffsets(left,right)
    self.TitleContainer:SetPoint("TOPLEFT",self,"TOPLEFT",left or 58,-1)
    self.TitleContainer:SetPoint("TOPRIGHT",self,"TOPRIGHT",right or -24,-1)
end
for _,name in ipairs({"TitledPanelMixin","DefaultPanelMixin","PortraitFrameMixin"}) do bind(name,title) end

local portrait={}
function portrait:GetPortrait() return self.PortraitContainer.portrait end
function portrait:HasPortraitTexture() return self.PortraitContainer.portrait:GetTexture() end
function portrait:SetBorder(name) NineSliceUtil.ApplyLayout(self.NineSlice,NineSliceUtil.GetLayout(name)) end
function portrait:SetPortraitToAsset(texture) self:GetPortrait():SetTexture(texture) end
portrait.SetPortraitTextureRaw=portrait.SetPortraitToAsset
function portrait:SetPortraitToUnit(unit) SetPortraitTexture(self:GetPortrait(),unit) end
function portrait:SetPortraitToBag(bag) C_Container.SetBagPortraitTexture(self:GetPortrait(),bag) end
function portrait:SetPortraitAtlasRaw(atlas,...) self:GetPortrait():SetAtlas(atlas,...) end
function portrait:SetPortraitTexCoord(...) self:GetPortrait():SetTexCoord(...) end
function portrait:SetPortraitShown(shown) self:GetPortrait():SetShown(shown) end
function portrait:SetPortraitToClassIcon(class)
    self:SetPortraitTextureRaw("Interface/TargetingFrame/UI-Classes-Circles")
    self:SetPortraitTexCoord(unpack(CLASS_ICON_TCOORDS[class:upper()]))
end
function portrait:SetPortraitToSpecIcon()
    local spec=C_SpecializationInfo.GetSpecialization()
    if spec~=nil then
        local icon=select(4,C_SpecializationInfo.GetSpecializationInfo(spec))
        if icon then
            self:SetPortraitTexCoord(0,1,0,1)
            self:SetPortraitToAsset(icon)
            return
        end
    end
    local _,class=UnitClass("player")
    self:SetPortraitToClassIcon(class)
end
function portrait:SetPortraitTextureSizeAndOffset(size,x,y)
    local texture=self:GetPortrait()
    texture:SetSize(size,size)
    texture:SetPoint("TOPLEFT",self,"TOPLEFT",x,y)
end
local function level(frame,value)
    if frame then
        assertsafe(value<10000,"Base level needs to be low enough to accomodate the existing layering")
        frame:SetFrameLevel(value)
    end
end
function portrait:SetFrameLevelsFromBaseLevel(base)
    level(self.NineSlice,base+500)
    level(self.PortraitContainer,base+400)
    level(self.TitleContainer,base+510)
    level(self.CloseButton,base+510)
end
bind("PortraitFrameMixin",portrait)

bind("PortraitFrameFlatBaseMixin",{SetBackgroundColor=function(self,color)
    local bg=self.Bg
    if not bg then return end
    local r,g,b,a=(color or PANEL_BACKGROUND_COLOR):GetRGBA()
    bg.BottomLeft:SetVertexColor(r,g,b,a)
    bg.BottomRight:SetVertexColor(r,g,b,a)
    bg.BottomEdge:SetColorTexture(r,g,b,a)
    bg.TopSection:SetColorTexture(r,g,b,a)
end})

-- Classic/SharedUIPanelTemplates.lua uses a direct title and optional high-resolution edges.
if era then
    bind("PortraitFrameTemplateMixin",{
        GetTitleText=function(self) return self.TitleText end,
        SetTitle=title.SetTitle,
        SetTitleFormatted=title.SetTitleFormatted,
        OnLoad=function(self)
            if not GetCVarBool("useHighResolutionUITextures") then return end
            self.PortraitFrame:SetAtlas("UI-Frame-Portrait-2x")
            self.TopRightCorner:SetAtlas("UI-Frame-TopCornerRight-2x")
            self.TopBorder:SetAtlas("_UI-Frame-TittleTile2x")
            self.BotLeftCorner:SetAtlas("UI-Frame-BotCornerLeft-2x")
            self.BotRightCorner:SetAtlas("UI-Frame-BotCornerRight-2x")
            self.BottomBorder:SetAtlas("_UI-Frame-Bot2x")
            self.LeftBorder:SetAtlas("!UI-Frame-LeftTile2x")
            self.RightBorder:SetAtlas("!UI-Frame-RightTile2x")
        end,
    })
end
