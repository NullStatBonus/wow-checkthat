# CheckThat — What level 9 cannot test

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

Level 9 runs with or without [Blizzard's own UI code](offline-and-recordings.md). This page lists what changes when that code is missing. `tools/level_gaps.py` writes it from a run of both ways.

Read with: Era 1.15.9.71313, Forever 1.60.1.71619.

## Behavior that differs

Our copies of these functions answer, but not as the game does. We compared the copied functions that the addon survey counts for 2 or more addon families. It does not count 19,131 copied table methods on Era and 33,112 copied table methods on Forever, so those are not compared.

| Function or window | Client | Without Blizzard's code |
|---|---|---|
| `CreateFramePool` | Era, Forever | The pool has no `DoesObjectBelongToPool`. |
| `CreateObjectPool` | Era | The pool has no `DoesObjectBelongToPool`. |
| `CreateScrollBoxListLinearView` | Era, Forever | Every row exists, also the ones out of view. Rows have no place on the screen and do not scroll. A change of the data builds new rows. The view has no `FindFrame`. |
| `CreateTexturePool` | Era, Forever | The pool has no `DoesObjectBelongToPool`. |
| `CreateUnsecuredObjectPool` | Era, Forever | The pool has no `DoesObjectBelongToPool`. |
| `CreateUnsecuredRegionPoolInstance` | Era, Forever | The pool has no `DoesObjectBelongToPool`. |
| `FindInTableIf` | Era | With no match it returns no value. The game returns nil. |
| `GameTooltip_SetDefaultAnchor` | Forever | The tooltip gets no anchor point. |
| `GetBindingName` | Era, Forever | It returns no value. The game returns the display name, or the binding itself when it has none. |
| `GetDifficultyColor` | Forever | It returns no colors for any difficulty. |
| `GetValueOrCallFunction` | Era | It returns nil and never calls the function. |
| `IsSecureCmd` | Era | It returns nothing, also for a secure command such as `/cast`. |
| `NineSliceUtil.ApplyLayoutByName` | Era, Forever | An unknown layout name makes empty pieces. The game's code makes none and raises an error. |
| `RaidNotice_AddMessage` | Forever | On Forever, `RaidWarningFrame:AddMessage` gets 3 values. The game passes 4, and the last one can be nil. |
| `RaidWarningUtil.AddMessage` | Forever | `RaidWarningFrame:AddMessage` gets 3 values. The game passes 4, and the last one can be nil. |
| `ScrollFrame_OnLoad` | Forever | The new scroll bar has no anchor points. It stays shown when there is nothing to scroll, and it reports nothing to scroll for a long child. |
| `ScrollUtil.AddAcquiredFrameCallback` | Era, Forever | After a change of the data, the callback runs again for every row. On Forever, `iterateExisting` also does not call back for the rows that exist. |
| `ScrollUtil.AddManagedScrollBarVisibilityBehavior` | Era, Forever | The scroll bar never hides, and the list keeps its old anchors. |
| `ScrollUtil.InitScrollBoxListWithScrollBar` | Era, Forever | The scroll bar does not follow the list, and it reports nothing to scroll. |
| `ScrollingEdit_OnTextChanged` | Era, Forever | The scroll frame jumps to the cursor in one `SetVerticalScroll` call. The game moves there in steps of half a page. |
| `ScrollingEdit_OnUpdate` | Forever | The scroll frame jumps to the cursor in one `SetVerticalScroll` call. The game moves there in steps of half a page. |
| `SecondsToTime` | Forever | The text holds the finished word, such as `1 Sec`. The game returns `1 \|4Sec:Sec;` and picks the word when it draws the text. |
| `SetClampedTextureRotation` | Era, Forever | The texture keeps its coordinates and size at every angle. The game also swaps width and height at 90 and 270 degrees. |
| `TaxiNodeOnButtonEnter` | Era, Forever | The flight cost line draws the coins with `\|T` texture markup. The game uses `\|A` atlas markup. |
| `UnitFrame_OnEnter` | Forever | The unit tooltip gets no anchor point. |
| `GameMenuFrame` | Era, Forever | The menu opens 1 pixel high, and its buttons have no place on the screen. |
| `SettingsPanel` | Era, Forever | Closing the settings does not open the game menu. |

<!-- readings: era CreateFramePool 7847a463, CreateObjectPool 6698b986, CreateScrollBoxListLinearView 0f92378e, CreateTexturePool 7847a463, CreateUnsecuredObjectPool 6698b986, CreateUnsecuredRegionPoolInstance 7847a463, FindInTableIf c9085e63, GetBindingName 5a183b7f, GetValueOrCallFunction ea1153b1, IsSecureCmd 1d5c4518, NineSliceUtil.ApplyLayoutByName 2cfa1799, ScrollUtil.AddAcquiredFrameCallback 5c900d77, ScrollUtil.AddManagedScrollBarVisibilityBehavior 23112e18, ScrollUtil.InitScrollBoxListWithScrollBar 3c058324, ScrollingEdit_OnTextChanged cbf43214, SetClampedTextureRotation be255550, TaxiNodeOnButtonEnter 1e9affc1, window GameMenuFrame 96f0b6f2, window SettingsPanel 63882402; forever CreateFramePool 7847a463, CreateScrollBoxListLinearView 0f92378e, CreateTexturePool 7847a463, CreateUnsecuredObjectPool 6698b986, CreateUnsecuredRegionPoolInstance 7847a463, GameTooltip_SetDefaultAnchor 8a746393, GetBindingName 5a183b7f, GetDifficultyColor c9e6f98b, NineSliceUtil.ApplyLayoutByName 2cfa1799, RaidNotice_AddMessage 48b362da, RaidWarningUtil.AddMessage 47ed464b, ScrollFrame_OnLoad 3531cc54, ScrollUtil.AddAcquiredFrameCallback bc0f0dfe, ScrollUtil.AddManagedScrollBarVisibilityBehavior 23112e18, ScrollUtil.InitScrollBoxListWithScrollBar 3c058324, ScrollingEdit_OnTextChanged cbf43214, ScrollingEdit_OnUpdate f7caea62, SecondsToTime 3421a225, SetClampedTextureRotation be255550, TaxiNodeOnButtonEnter 1e9affc1, UnitFrame_OnEnter 58603991, window GameMenuFrame d2e02969, window SettingsPanel 63882402 -->

## Behavior that matches

One scenario for each function gave the same result both ways, and another result with the function emptied out. Other inputs can still differ.

**Era, 78 of 92:** `AnchorUtil.CreateAnchor`, `ApproximatelyEqual`, `AuraUtil.CreateFilterString`, `AuraUtil.FindAura`, `AuraUtil.ForEachAura`, `AuraUtil.SetAuraBorderAtlas`, `AuraUtil.SetAuraBorderColor`, `AuraUtil.UnpackAuraData`, `BonusRollFrame_StartBonusRoll`, `BuildColoredListString`, `CallbackRegistryMixin.OnLoad`, `CinematicFrame_CancelCinematic`, `ConfirmOrLeaveBattlefield`, `ContainsIf`, `CooldownFrame_Clear`, `CooldownFrame_Set`, `CreateAnchor`, `CreateAtlasMarkup`, `CreateTextureMarkup`, `DevTools_Dump`, `ExecuteFrameScript`, `FCFTab_UpdateColors`, `FCF_SetChatWindowFontSize`, `FCF_SetWindowName`, `FloatingChatFrame_Update`, `FrameDeltaLerp`, `FrameUtil.RegisterFrameForEvents`, `GameTooltip_ShowCompareItem`, `GetAppropriateTooltip`, `GetBindingFromClick`, `GetCVar`, `GetCVarBool`, `GetCVarDefault`, `GetQuestIDFromLogIndex`, `GetTexCoordsByGrid`, `GridLayoutUtil.ApplyGridLayout`, `GridLayoutUtil.CreateStandardGridLayout`, `GroupLootContainer_RemoveFrame`, `HybridScrollFrame_GetOffset`, `IsBagOpen`, `MenuTemplates.AttachAutoHideCancelButton`, `MenuTemplates.AttachAutoHideGearButton`, `MenuVariants.CreateDivider`, `MenuVariants.CreateFontString`, `MergeTable`, `MoneyFrame_SetMaxDisplayWidth`, `NineSliceUtil.ApplyLayout`, `PlayerFrame_UpdateStatus`, `PutKeyInKeyRing`, `QuestFrameGreetingPanel_OnShow`, `QuestInfo_GetRewardButton`, `QuestLog_Update`, `RaidNotice_AddMessage`, `RoundToSignificantDigits`, `RunNextFrame`, `SafePack`, `SafeUnpack`, `SelectGossipOption`, `SetCVar`, `SetItemRef`, `SetUIPanelAttribute`, `SharedTooltip_SetBackdropStyle`, `ShouldShowName`, `TextureLoadingGroupMixin.RemoveTexture`, `ToggleAllBags`, `ToggleBag`, `ToggleQuestLog`, `UIDropDownMenu_JustifyText`, `UIFrameFadeIn`, `UIFrameFadeOut`, `UIFrameFlash`, `UIFrameFlashStop`, `UIParentLoadAddOn`, `UnitFramePortrait_Update`, `UnitHasMana`, `Wrap`, `WrapTextInColorCode`, `tCompare`

**Forever, 140 of 160:** `AnchorUtil.CreateAnchor`, `ApproximatelyEqual`, `AuraContainerInbound.GetDefaultAuraDurationFormatter`, `AuraUtil.CreateFilterString`, `AuraUtil.FindAura`, `AuraUtil.ForEachAura`, `AuraUtil.GetAuraBorderColor`, `AuraUtil.SetAuraBorderAtlas`, `AuraUtil.UnpackAuraData`, `BNet_GetBNetAccountName`, `CalculateAngleBetween`, `CalculateDistance`, `CalculateDistanceSq`, `CinematicFrame_CancelCinematic`, `ClampDegrees`, `ClampMod`, `ClearActionButtonCooldowns`, `ConfirmOrLeaveBattlefield`, `ContainsIf`, `CooldownFrame_Clear`, `CooldownFrame_Set`, `CreateAnchor`, `CreateAtlasMarkup`, `CreateColorFromHexString`, `CreateColorFromRGBAHexString`, `CreateDataProvider`, `CreateIndexRangeDataProvider`, `CreateMinimalSliderFormatter`, `CreateScrollBoxLinearView`, `CreateTreeDataProvider`, `CreateVector2D`, `CreateVector3D`, `CursorOnUpdate`, `CursorUpdate`, `DeltaLerp`, `DevTools_Dump`, `EditBox_ClearFocus`, `EditBox_ClearHighlight`, `EditBox_HighlightText`, `EventUtil.ContinueOnAddOnLoaded`, `EventUtil.RegisterOnceFrameEventAndCallback`, `ExecuteFrameScript`, `ExportUtil.MakeExportDataStream`, `FCFTab_UpdateColors`, `FCF_SavePositionAndDimensions`, `FCF_SetChatWindowFontSize`, `FCF_SetWindowName`, `FauxScrollFrame_GetOffset`, `FauxScrollFrame_OnVerticalScroll`, `FauxScrollFrame_SetOffset`, `FauxScrollFrame_Update`, `FloatingChatFrame_Update`, `FlyoutButtonMixin.OnEnter`, `FlyoutButtonMixin.OnLeave`, `FormatLargeNumber`, `FrameDeltaLerp`, `FrameUtil.RegisterFrameForEvents`, `GameLimitedMode_IsActive`, `GameTooltip_AddBlankLineToTooltip`, `GameTooltip_AddColoredDoubleLine`, `GameTooltip_AddColoredLine`, `GameTooltip_AddErrorLine`, `GameTooltip_AddHighlightLine`, `GameTooltip_AddInstructionLine`, `GameTooltip_AddNormalLine`, `GameTooltip_SetTitle`, `GameTooltip_ShowCompareItem`, `GamepadMode.AddGamepadIconToButton`, `GetAppropriateTooltip`, `GetBindingFromClick`, `GetCVar`, `GetCVarBool`, `GetCVarDefault`, `GetCVarNumberOrDefault`, `GetClassAtlas`, `GetCreatureDifficultyColor`, `GetMoneyString`, `GetQuestDifficultyColor`, `GetRelativeDifficultyColor`, `GetTexCoordsByGrid`, `GetWeaponEnchantInfo`, `GridLayoutUtil.ApplyGridLayout`, `GridLayoutUtil.CreateStandardGridLayout`, `GroupLootContainer_RemoveFrame`, `HybridScrollFrame_GetOffset`, `IsWatchingHonorAsXP`, `LinkUtil.ExtractLink`, `LinkUtil.RegisterLinkHandler`, `MenuVariants.CreateDivider`, `MenuVariants.CreateFontString`, `MergeTable`, `MinimapUtil.SetTrackingFilterByFilterIndex`, `NegateIf`, `NineSliceUtil.ApplyLayout`, `PVPReadyDialog_Display`, `PartyUtil.GetPhasedReasonString`, `PixelUtil.GetNearestPixelSize`, `PixelUtil.GetPixelToUIUnitFactor`, `PixelUtil.SetHeight`, `PixelUtil.SetPoint`, `PixelUtil.SetSize`, `PixelUtil.SetWidth`, `PlayerMovementFrameFader.RemoveFrame`, `PlayerUtil.GetCurrentSpecID`, `PutKeyInKeyRing`, `QuestFrameGreetingPanel_OnShow`, `QuestInfo_GetRewardButton`, `RandomFloatInRange`, `RoundToSignificantDigits`, `RunNextFrame`, `SafeUnpack`, `ScrollUtil.InitScrollBoxWithScrollBar`, `ScrollUtil.RegisterScrollBoxWithScrollBar`, `ScrollingEdit_OnCursorChanged`, `SearchBoxTemplate_OnTextChanged`, `SecondsToClock`, `SecondsToTimeAbbrev`, `SelectGossipOption`, `SetCVar`, `SetItemRef`, `SetUIPanelAttribute`, `ShouldShowName`, `Sign`, `Square`, `TextureLoadingGroupMixin.AddTexture`, `TextureLoadingGroupMixin.RemoveTexture`, `ToggleCharacter`, `ToggleQuestLog`, `TooltipUtil.GetDisplayedItem`, `UIFrameFadeIn`, `UIFrameFadeOut`, `UiMapPoint.CreateFromCoordinates`, `UnitFrameUtil.GetArenaOpponentSpecDisplayInfo`, `UnitFrameUtil.UpdateArenaOpponentSpecDisplay`, `UnitFrameUtil.UpdateUnitFrameRoleIcon`, `UnitFrameUtil.UpdateUnitPvPIndicator`, `WithinRange`, `WithinRangeExclusive`, `Wrap`, `WrapTextInColorCode`

## Functions with no real answer

Without Blizzard's code these return nothing or a default value. The addon survey found no use of them, but it does not count most table methods. Check the ones your addon calls.

| Client | Global functions | `C_` functions | Table methods | Tables with the most |
|---|---|---|---|---|
| Era | 1,013 | 0 | 1,461 | `StaticPopupDialogs` 109, `CatalogShopUtil` 32, `SlashCmdList` 22, `CatalogShopDefaultProductCardMixin` 21, `CollectionWardrobeUtil` 18, `ClubFinderCommunitiesCardMixin` 16, `SettingsRegistrar` 15, `ClubFinderGuildCardMixin` 13, `ClubFinderGuildCardsMixin` 13, `ClubFinderPendingGuildCardsMixin` 13, `ClubFinderGuildCardsBaseMixin` 12, `ClubFinderOptionsMixin` 12 |
| Forever | 1,315 | 2 | 6,967 | `StaticPopupDialogs` 124, `CooldownViewerSettingsMixin` 74, `CharacterFrameMixin` 42, `FriendsListSocialCardMixin` 39, `QuestSessionManagerMixin` 37, `SlashCmdList` 37, `Class_EquipProfessionGear` 36, `CooldownViewerSettingsBarItemMixin` 36, `EventToastWeeklyRewardUpgradeToastMixin` 36, `WorldMapBountyBoardMixin` 36, `CooldownViewerSettingsItemMixin` 35, `GamepadMainActionBarFrameMixin` 34 |

## Windows

These real windows have tests only with Blizzard's code: `AuctionFrame`, `AuctionHouseFrame`, `ClassTrainerFrame`, `ColorPickerFrame`, `MacroFrame`, `MailFrame`, `MerchantFrame`.

Most other window frames exist after login either way, so a frame that exists proves nothing about its controls. For the evidence on each window, open the [window inventory](stock-windows.html).

## What Blizzard's code does not add

Server answers, artwork and combat limits still need the game. See [the support rubric](support-rubric.md).
