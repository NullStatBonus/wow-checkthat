# CheckThat — What level 9 cannot test

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

Level 9 runs with or without [Blizzard's own UI code](offline-and-recordings.md). This page lists what changes when that code is missing. `tools/level_gaps.py` writes it from a run of both ways.

Read with: Era 1.15.9.71313, Forever 1.60.1.71619.

## Behavior that differs

Our copies of these functions answer, but not as the game does. We compared every copied function that 3 or more addon families use.

| Function or window | Client | Without Blizzard's code |
|---|---|---|
| `CreateScrollBoxListLinearView` | Era, Forever | Every row exists, also the ones out of view. Rows have no place on the screen and do not scroll. A change of the data builds new rows. |
| `GameTooltip_SetDefaultAnchor` | Forever | The tooltip gets no anchor point. |
| `ScrollUtil.AddManagedScrollBarVisibilityBehavior` | Forever | The scroll bar never hides, and the list keeps its old anchors. |
| `ScrollUtil.InitScrollBoxListWithScrollBar` | Forever | The scroll bar does not follow the list, and it reports nothing to scroll. |
| `SecondsToTime` | Forever | The text holds the finished word, such as `1 Sec`. The game returns `1 \|4Sec:Sec;` and picks the word when it draws the text. |
| `SetClampedTextureRotation` | Era, Forever | The texture keeps its coordinates at every angle. |
| `GameMenuFrame` | Era, Forever | The menu opens 1 pixel high, and its buttons have no place on the screen. |
| `SettingsPanel` | Era, Forever | Closing the settings does not open the game menu. |

## Behavior that matches

One scenario for each function gave the same result both ways. Other inputs can still differ.

**Era, 40 of 42:** `AnchorUtil.CreateAnchor`, `AuraUtil.ForEachAura`, `AuraUtil.UnpackAuraData`, `CallbackRegistryMixin.OnLoad`, `CooldownFrame_Clear`, `CooldownFrame_Set`, `CreateAnchor`, `CreateAtlasMarkup`, `CreateFramePool`, `CreateObjectPool`, `CreateTextureMarkup`, `CreateTexturePool`, `CreateUnsecuredRegionPoolInstance`, `DevTools_Dump`, `ExecuteFrameScript`, `FCF_SetChatWindowFontSize`, `FCF_SetWindowName`, `FrameDeltaLerp`, `GameTooltip_ShowCompareItem`, `GetAppropriateTooltip`, `GetBindingFromClick`, `GetCVar`, `GetCVarBool`, `GetCVarDefault`, `MergeTable`, `NineSliceUtil.ApplyLayout`, `QuestLog_Update`, `RaidNotice_AddMessage`, `RunNextFrame`, `SafeUnpack`, `SelectGossipOption`, `SetCVar`, `SetItemRef`, `SetUIPanelAttribute`, `TextureLoadingGroupMixin.RemoveTexture`, `ToggleBag`, `ToggleQuestLog`, `UIFrameFadeOut`, `UIParentLoadAddOn`, `WrapTextInColorCode`

**Forever, 76 of 82:** `AnchorUtil.CreateAnchor`, `ApproximatelyEqual`, `AuraUtil.ForEachAura`, `AuraUtil.UnpackAuraData`, `CooldownFrame_Clear`, `CooldownFrame_Set`, `CreateAnchor`, `CreateAtlasMarkup`, `CreateColorFromHexString`, `CreateDataProvider`, `CreateFramePool`, `CreateScrollBoxLinearView`, `CreateTexturePool`, `CreateUnsecuredObjectPool`, `CreateUnsecuredRegionPoolInstance`, `CreateVector2D`, `CursorUpdate`, `DeltaLerp`, `DevTools_Dump`, `EditBox_ClearFocus`, `EventUtil.ContinueOnAddOnLoaded`, `EventUtil.RegisterOnceFrameEventAndCallback`, `FCF_SetChatWindowFontSize`, `FCF_SetWindowName`, `FauxScrollFrame_GetOffset`, `FauxScrollFrame_OnVerticalScroll`, `FauxScrollFrame_SetOffset`, `FauxScrollFrame_Update`, `FrameDeltaLerp`, `GameTooltip_AddBlankLineToTooltip`, `GameTooltip_AddColoredLine`, `GameTooltip_AddInstructionLine`, `GameTooltip_AddNormalLine`, `GameTooltip_SetTitle`, `GameTooltip_ShowCompareItem`, `GetAppropriateTooltip`, `GetBindingFromClick`, `GetCVar`, `GetCVarBool`, `GetCVarDefault`, `GetClassAtlas`, `GetCreatureDifficultyColor`, `GetMoneyString`, `GetQuestDifficultyColor`, `GetRelativeDifficultyColor`, `GetWeaponEnchantInfo`, `MergeTable`, `NineSliceUtil.ApplyLayout`, `PixelUtil.GetNearestPixelSize`, `PixelUtil.GetPixelToUIUnitFactor`, `PixelUtil.SetHeight`, `PixelUtil.SetPoint`, `PixelUtil.SetSize`, `PixelUtil.SetWidth`, `RaidWarningUtil.AddMessage`, `RoundToSignificantDigits`, `RunNextFrame`, `ScrollUtil.InitScrollBoxWithScrollBar`, `ScrollUtil.RegisterScrollBoxWithScrollBar`, `ScrollingEdit_OnCursorChanged`, `SearchBoxTemplate_OnTextChanged`, `SecondsToTimeAbbrev`, `SelectGossipOption`, `SetCVar`, `SetItemRef`, `SetUIPanelAttribute`, `TextureLoadingGroupMixin.RemoveTexture`, `ToggleCharacter`, `ToggleQuestLog`, `TooltipUtil.GetDisplayedItem`, `UIFrameFadeIn`, `UiMapPoint.CreateFromCoordinates`, `UnitFrameUtil.GetArenaOpponentSpecDisplayInfo`, `UnitFrameUtil.UpdateUnitFrameRoleIcon`, `UnitFrameUtil.UpdateUnitPvPIndicator`, `Wrap`

## Functions with no real answer

Without Blizzard's code these return nothing or a default value. The addon survey found no use of the global ones. It does not count most table methods, so check yours.

| Client | Global functions | Table methods | Tables with the most |
|---|---|---|---|
| Era | 1,013 | 1,461 | `StaticPopupDialogs` 109, `CatalogShopUtil` 32, `SlashCmdList` 22, `CatalogShopDefaultProductCardMixin` 21, `CollectionWardrobeUtil` 18, `ClubFinderCommunitiesCardMixin` 16, `SettingsRegistrar` 15, `ClubFinderGuildCardMixin` 13, `ClubFinderGuildCardsMixin` 13, `ClubFinderPendingGuildCardsMixin` 13, `ClubFinderGuildCardsBaseMixin` 12, `ClubFinderOptionsMixin` 12 |
| Forever | 1,317 | 6,967 | `StaticPopupDialogs` 124, `CooldownViewerSettingsMixin` 74, `CharacterFrameMixin` 42, `FriendsListSocialCardMixin` 39, `QuestSessionManagerMixin` 37, `SlashCmdList` 37, `Class_EquipProfessionGear` 36, `CooldownViewerSettingsBarItemMixin` 36, `EventToastWeeklyRewardUpgradeToastMixin` 36, `WorldMapBountyBoardMixin` 36, `CooldownViewerSettingsItemMixin` 35, `GamepadMainActionBarFrameMixin` 34 |

## Windows

These real windows have tests only with Blizzard's code: `AuctionFrame`, `AuctionHouseFrame`, `ClassTrainerFrame`, `ColorPickerFrame`, `MacroFrame`, `MailFrame`, `MerchantFrame`.

Most other window frames exist after login either way, so a frame that exists proves nothing about its controls. For the evidence on each window, open the [window inventory](stock-windows.html).

## What Blizzard's code does not add

Server answers, artwork and combat limits still need the game. See [the support rubric](support-rubric.md).
