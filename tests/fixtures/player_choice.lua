-- The 71427 census omits the load-on-demand Blizzard_PlayerChoice panel. Restore only the
-- declarations used by these tests from the 71346 slice, verified against the pinned Lua and XML.
local surface = ...
for name, methods in pairs({
    PlayerChoiceFrameMixin = "GetObjectGUID ResetPlayerChoiceOptionHeightData GetPlayerChoiceOptionHeightData",
    PlayerChoiceBaseOptionAlignedSectionMixin = "SetPaddedHeight",
    PlayerChoiceBaseOptionButtonTemplateMixin = "OnConfirm",
    PlayerChoiceBaseOptionTemplateMixin = "AlignSections CollectAlignedSectionMaxHeights GetFillerFrame GetItemQualityForRarity "
        .. "GetMinOptionHeight GetOptionFontInfo GetTextureKit OnHide OnLoad Reset SetMinHeight Setup SetupButtons SetupFrame "
        .. "SetupHeader SetupOptionText SetupRewards SetupSubHeader SetupTextFonts SetupTextureKitOnRegions SetupWidgets WidgetInit WidgetsLayout",
    PlayerChoiceBaseOptionTextTemplateMixin = "OnLoad SetUseHTML SetText ClearText",
    PlayerChoiceCypherOptionTemplateMixin = "GetTextureKitRegionTable",
    PlayerChoiceGenericPowerChoiceOptionTemplateMixin = "GetTextureKitRegionTable",
    PlayerChoiceTorghastOptionTemplateMixin = "GetTextureKitRegionTable",
    PlayerChoiceCovenantChoiceOptionTemplateMixin = "GetOptionFontInfo OnShow Reset SetupHeader SetupRewards SetupSubHeader SetupTextFonts SetupButtons",
    PlayerChoiceNormalOptionGridTemplateMixin = "Reset",
    PlayerChoicePowerChoiceTemplateMixin = "OnSelected Reset SetupRewards SetupSubHeader",
}) do
    local t = {}
    for method in methods:gmatch("%S+") do t[method] = "function" end
    surface.game.tables[name] = surface.game.tables[name] or t
end
return surface
