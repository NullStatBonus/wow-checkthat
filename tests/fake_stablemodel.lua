-- Blizzard_StableUI/Shared/Blizzard_StableUI_Shared.lua, loaded for Camelot.
local st,installed,era=...
if era or not rawget(_G,"StablePetModelSceneMixin") then return end

local function bind(name,key,fn,parent)
    local path=name.."."..key
    if st.generated[path] and _G[name][key]==st.generated[path] then
        _G[name][key]=fn
        st.generated[path],st.installedFrom[path]=nil,parent and st.installedFrom[parent] or "fake_stablemodel.lua"
        if parent then
            st.inheritedFrom=st.inheritedFrom or {}
            st.inheritedFrom[path]=parent
        end
        installed[#installed+1]=path
    end
end
bind("StableUtils","ClearPetCursor",function()
    if GetCursorInfo()=="pet" then ClearCursor() end
end)
local scene={}
function scene:OnLoad()
    ModelSceneMixin.OnLoad(self)
    self.ControlFrame:SetModelScene(self)
end
function scene:OnMouseDown(button)
    ModelSceneMixin.OnMouseDown(self,button)
    if button=="RightButton" then StableUtils.ClearPetCursor() end
end
function scene:SetPet(pet)
    if not pet then return end
    self:UpdatePetModel(pet)
    self:UpdateBackgroundForPet(pet)
    if self.PetInfo then self.PetInfo:SetPet(pet) end
end
function scene:UpdatePetModel(pet)
    if not pet then return end
    self:TransitionToModelSceneID(pet.uiModelSceneID,CAMERA_TRANSITION_TYPE_IMMEDIATE,CAMERA_MODIFICATION_TYPE_DISCARD,true)
    local actor=self:GetActorByTag("pet")
    if actor then
        actor:Hide()
        actor:SetOnModelLoadedCallback(GenerateClosure(self.OnModelLoaded,actor))
        actor:SetModelByCreatureDisplayID(pet.displayID)
    end
end
function scene:OnModelLoaded(actor) actor:Show() end
local backgrounds={
    [STABLE_PET_SPEC_CUNNING]="hunter-stable-bg-art_cunning",
    [STABLE_PET_SPEC_FEROCITY]="hunter-stable-bg-art_ferocity",
    [STABLE_PET_SPEC_TENACITY]="hunter-stable-bg-art_tenacity",
}
function scene:UpdateBackgroundForPet(pet)
    local atlas=backgrounds[pet.specialization]
    if atlas then self.Background:SetAtlas(atlas,TextureKitConstants.UseAtlasSize) end
end
for key,fn in pairs(scene) do bind("StablePetModelSceneMixin",key,fn) end
for key,fn in pairs(PanningModelSceneMixin) do
    local path="PanningModelSceneMixin."..key
    local source=st.installedFrom[path]
    if (source=="fake_modelscene.lua" or source=="blizzard-ui") and not st.generated[path] and not (st.clientHooks and st.clientHooks[path]) and type(fn)=="function" then
        bind("StablePetModelSceneMixin",key,fn,path)
    end
end

-- Camelot/Blizzard_StableUI.xml. Apply the stable overrides after inherited
-- scripts, then load the scene with its controls present.
function st.setupStableModel(frame)
    if not frame then return end
    local s=CreateFrame("ModelScene",nil,frame,"PanningModelSceneMixinTemplate")
    frame.modelScene=s
    s:SetPoint("TOPLEFT",frame,"TOPLEFT",6,-72)
    s:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-6,150)
    s.Background=s:CreateTexture(nil,"BACKGROUND")
    s.Background:SetAtlas("ui-stables-pet-model-bg")
    s.Background:SetAllPoints(s)
    s.PetShadow=s:CreateTexture(nil,"ARTWORK")
    s.PetShadow:SetAtlas("perks-char-shadow")
    s.PetShadow:SetAlpha(.6)
    s.PetShadow:SetSize(410,90)
    s.PetShadow:SetPoint("CENTER",-8,-80)
    s.ControlFrame=CreateFrame("Frame",nil,s,"ModelSceneControlFrameTemplate")
    s.ControlFrame:SetPoint("TOP",0,-10)
    Mixin(s,StablePetModelSceneMixin)
    s:SetScript("OnMouseDown",s.OnMouseDown)
    s:OnLoad()
end
st.setupStableModel(rawget(_G,"PetStableFrame"))
