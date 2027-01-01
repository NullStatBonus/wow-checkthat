# CheckThat — Blizzard windows

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

Find a Blizzard frame before you write an addon test. At offline levels 10 and 11, CheckThat loads pinned Blizzard UI code (`ct setup --ui-source`). This summary lists the reviewed stock hosts, tabs, common windows, and checked windows from the pinned builds below.

For interactive filtering and JSON export across all frames (including dialog models, partial, unknown, and off-track candidates), open `docs/stock-windows.html` locally in a browser from a checkout or unpacked toolkit.

## Build summary

| Client | Build | Stock hosts | Stock tabs | Checked windows | Dialog models | Partial | Unknown |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Classic Era | `1.15.9.71313` | 6 | 7 | 167 | 84 | 176 | 362 |
| WoW Forever | `1.60.1.71619` | 6 | 7 | 241 | 96 | 189 | 524 |

## Stock hosts and tabs

These stock windows and their tabs have dedicated interaction scenarios (open, interact, switch tabs, close, reopen, and reload). See [Test against a Blizzard window](visual-setup.md#test-against-a-blizzard-window) for an example.

| Client | Window / Tab | Kind | Trigger | What ran | Limits |
| --- | --- | --- | --- | --- | --- |
| Classic Era | `AuctionFrame` | Stock host | `ctx.state({auctions={open=true}})` | Stock tabs, labels, geometry, session events, close, reopen and reload. | Live prices, sale timing and cancellation are outside this check. |
| Classic Era | `ClassTrainerFrame` | Stock host | `ctx.character({trainer={services=…}}) then OpenTrainer()` | Train once, charge once, refresh the service, close, reopen and reload. | The service list and price come from the fixture. |
| Classic Era | `ColorPickerFrame` | Stock host | `ColorPickerFrame:SetupColorPickerAndShow(info)` | Resize for opacity, cancel to restore, reopen and accept with stock buttons. | A programmatic RGB change does not establish native swatch or HSV callback behavior. |
| Classic Era | `MacroFrame` | Stock host | `MacroFrame_LoadUI() and ShowUIPanel(MacroFrame)` | Edit, save on close and reopen without a duplicate edit. | Only the simulated macro store changes. Macro execution is outside scope. |
| Classic Era | `MailFrame` | Stock host | `ctx.character({mail={open=true, draft={price=30}, {sender=…, subject=…}}})` | Inbox subjects, sender, Send Mail and Inbox tabs, close, reopen and reload. | Postage is supplied. No delivery or server response is tested. |
| Classic Era | `MerchantFrame` | Stock host | `ctx.character({merchant={items=…}})` | Stock display, purchase from a fixture, inventory, balance, buyback tab and refresh. | No transaction reaches a service. Supply item details and advance a frame for updates. |
| Classic Era | `AuctionFrameTab1` | Stock tab | `ctx.state({auctions={open=true}})` | Label and bounds on the real auction window. | Tab content and live transactions need separate tests. |
| Classic Era | `AuctionFrameTab2` | Stock tab | `ctx.state({auctions={open=true}})` | Label and bounds on the real auction window. | Tab content and live transactions need separate tests. |
| Classic Era | `AuctionFrameTab3` | Stock tab | `ctx.state({auctions={open=true}})` | Label and bounds on the real auction window. | Tab content and live transactions need separate tests. |
| Classic Era | `MailFrameTab1` | Stock tab | `ctx.character({mail={open=true, draft={price=30}, {sender=…, subject=…}}})` | Stock tab selection and return. | Server behavior and native artwork are outside this check. |
| Classic Era | `MailFrameTab2` | Stock tab | `ctx.character({mail={open=true, draft={price=30}, {sender=…, subject=…}}})` | Stock tab selection and return. | Server behavior and native artwork are outside this check. |
| Classic Era | `MerchantFrameTab1` | Stock tab | `ctx.character({merchant={items=…}})` | Stock tab selection and return. | Server behavior and native artwork are outside this check. |
| Classic Era | `MerchantFrameTab2` | Stock tab | `ctx.character({merchant={items=…}})` | Stock tab selection and return. | Server behavior and native artwork are outside this check. |
| WoW Forever | `AuctionHouseFrame` | Stock host | `ctx.state({auctions={open=true}})` | Stock tabs, labels, geometry, session events, close, reopen and reload. | Live prices, sale timing and cancellation are outside this check. |
| WoW Forever | `ClassTrainerFrame` | Stock host | `ctx.character({trainer={services=…}}) then OpenTrainer()` | Train once, charge once, refresh the service, close, reopen and reload. | The service list and price come from the fixture. |
| WoW Forever | `ColorPickerFrame` | Stock host | `ColorPickerFrame:SetupColorPickerAndShow(info)` | Resize for opacity, cancel to restore, reopen and accept with stock buttons. | A programmatic RGB change does not establish native swatch or HSV callback behavior. |
| WoW Forever | `MacroFrame` | Stock host | `MacroFrame_LoadUI() and ShowUIPanel(MacroFrame)` | Edit, save on close and reopen without a duplicate edit. | Only the simulated macro store changes. Macro execution is outside scope. |
| WoW Forever | `MailFrame` | Stock host | `ctx.character({mail={open=true, draft={price=30}, {sender=…, subject=…}}})` | Inbox subjects, sender, Send Mail and Inbox tabs, close, reopen and reload. | Postage is supplied. No delivery or server response is tested. |
| WoW Forever | `MerchantFrame` | Stock host | `ctx.character({merchant={items=…}})` | Stock display, purchase from a fixture, inventory, balance, buyback tab and refresh. | No transaction reaches a service. Supply item details and advance a frame for updates. |
| WoW Forever | `AuctionHouseFrame.AuctionsTab` | Stock tab | `ctx.state({auctions={open=true}})` | Label and bounds on the real auction window. | Tab content and live transactions need separate tests. |
| WoW Forever | `AuctionHouseFrame.BuyTab` | Stock tab | `ctx.state({auctions={open=true}})` | Label and bounds on the real auction window. | Tab content and live transactions need separate tests. |
| WoW Forever | `AuctionHouseFrame.SellTab` | Stock tab | `ctx.state({auctions={open=true}})` | Label and bounds on the real auction window. | Tab content and live transactions need separate tests. |
| WoW Forever | `MailFrameTab1` | Stock tab | `ctx.character({mail={open=true, draft={price=30}, {sender=…, subject=…}}})` | Stock tab selection and return. | Server behavior and native artwork are outside this check. |
| WoW Forever | `MailFrameTab2` | Stock tab | `ctx.character({mail={open=true, draft={price=30}, {sender=…, subject=…}}})` | Stock tab selection and return. | Server behavior and native artwork are outside this check. |
| WoW Forever | `MerchantFrameTab1` | Stock tab | `ctx.character({merchant={items=…}})` | Stock tab selection and return. | Server behavior and native artwork are outside this check. |
| WoW Forever | `MerchantFrameTab2` | Stock tab | `ctx.character({merchant={items=…}})` | Stock tab selection and return. | Server behavior and native artwork are outside this check. |

## Common reviewed windows

Frequently hooked windows with dedicated scenarios or reviewed open/close triggers.

| Client | Window | Status | Trigger | What ran | Limits |
| --- | --- | --- | --- | --- | --- |
| Classic Era | `BankFrame` | Checked window | `ctx.state({bank={open=true, [0]={canView=true, tabs={}}}})` | Opens with 2 named controls, closes and opens again at level 10. | The artwork, the place on the screen and the answers of a live server have no proof. |
| Classic Era | `CharacterFrame` | Checked window | `ToggleCharacter("PaperDollFrame")` | Opens with 5 named controls, closes and opens again at level 10. | The artwork, the place on the screen and the answers of a live server have no proof. |
| Classic Era | `ChatFrame1` | Checked window | `print(text), a CHAT_MSG event or ChatFrame_OpenChat(text)` | Tested flow at level 10. Opens with 5 named controls, closes and opens again at level 10. | tests/test_level10_windows.lua checks printing, a filter, the tabs, the edit box and sending. Wrapped lines, scrolling and the fade have no proof. |
| Classic Era | `ContainerFrame1` | Checked window | `ToggleBackpack()` | Opens with 5 named controls, closes and opens again at level 10. | The artwork, the place on the screen and the answers of a live server have no proof. |
| Classic Era | `EditModeManagerFrame` | Checked window | `ShowUIPanel(EditModeManagerFrame)` | Tested flow at level 10. Opens with 5 named controls, closes and opens again at level 10. | tests/test_level10_windows.lua checks entering, a selected and moved frame, taking the move back and leaving. Saving a layout and the grid have no proof. |
| Classic Era | `FriendsFrame` | Checked window | `ToggleFriendsFrame()` | Opens with 5 named controls, closes and opens again at level 10. | The artwork, the place on the screen and the answers of a live server have no proof. |
| Classic Era | `GameTooltip` | Checked window | `GameTooltip:SetOwner(frame, anchor), a Set method and Show()` | Tested flow at level 10. Opens with 2 named controls, closes and opens again at level 10. | tests/test_level10_tooltip.lua checks the owner, the anchor type, the lines, a comparison, a status bar, hide and reuse. The size, the place beside the owner and the health bar of a unit have no proof (#1133). |
| Classic Era | `GossipFrame` | Checked window | `ctx.character({gossip={text=…, options={}}})` | Opens with 5 named controls, closes and opens again at level 10. | The artwork, the place on the screen and the answers of a live server have no proof. |
| Classic Era | `LFGParentFrame` | Partial | `ShowLFGParentFrame() on Forever, LFGVanilla_ShowFrame() on Era` | Opens with 5 named controls, closes and opens again at level 10. | A recorded model stands in for Blizzard's XML (#1184). The artwork, the place on the screen and the answers of a live server have no proof. |
| Classic Era | `PlayerCastingBarFrame` | Checked window | `ctx.character({casting={player={…}}})` | Tested flow at level 10. Opens with 1 named control, closes and opens again at level 10. | tests/test_level10_windows.lua checks a cast, a delay, its end, an interrupt and a channel. The artwork and the time of the fade have no proof. |
| Classic Era | `PlayerFrame` | Checked window | `ctx.character({player={…}}) or ctx.combat(true)` | Tested flow at level 10. Opens with 5 named controls, closes and opens again at level 10. | tests/test_level10_windows.lua checks health, power, level and combat. The artwork, the rest state and vehicles have no proof. |
| Classic Era | `QuestFrame` | Checked window | `ctx.character({questgiver={available=…}})` | Opens with 3 named controls, closes and opens again at level 10. | The artwork, the place on the screen and the answers of a live server have no proof. |
| Classic Era | `SettingsPanel` | Checked window | `Settings.OpenToCategory(id)` | Tested flow at level 9. Opens with 5 named controls, closes and opens again at level 10. | tests/test_level9_settingspanel.lua checks opening by ID, the category list, the rows, a changed value, the tabs, close and reopen. The artwork, the search box and gamepad focus have no proof. Without Blizzard's UI code, Close does not open the game menu. |
| Classic Era | `SpellBookFrame` | Checked window | `ToggleSpellBook("spell")` | Tested flow at level 10. Opens with 5 named controls, closes and opens again at level 10. | tests/test_level10_windows.lua checks opening, a school tab, the first button and closing on Era. The artwork and the cooldowns have no proof. Forever has no such window. |
| Classic Era | `TradeSkillFrame` | Partial | `ctx.character({tradeskill={open=true,recipes={}}})` | After the trigger · absent | Skill data does not establish stock recipe controls. |
| Classic Era | `UIErrorsFrame` | Checked window | `UI_ERROR_MESSAGE, UI_INFO_MESSAGE or UIErrorsFrame:AddExternalErrorMessage(text)` | Tested flow at level 10. Opens, closes and opens again at level 10. | tests/test_level10_windows.lua checks the text, the colors and an event that an addon takes away. The fade and the place of the lines have no proof. |
| Classic Era | `WorldMapFrame` | Checked window | `ToggleWorldMap()` | Tested flow at level 10. Opens with 5 named controls, closes and opens again at level 10. | tests/test_level10_windows.lua checks opening, a changed map, the parent map, the canvas and closing with Blizzard's code. The place of the panel, the pins and the art have no proof. |
| WoW Forever | `AddonCompartmentFrame` | Checked window | `AddonCompartmentFrame:RegisterAddon(info) or AddonCompartmentFunc in the TOC, then a click` | Tested flow at level 9. Opens with 1 named control, closes and opens again at level 10. | tests/test_level9_compartment.lua checks the count and the entry callbacks. The place at the minimap and the artwork have no proof. |
| WoW Forever | `BankFrame` | Checked window | `ctx.state({bank={open=true, [0]={canView=true, tabs={}}}})` | Opens with 5 named controls, closes and opens again at level 10. | The artwork, the place on the screen and the answers of a live server have no proof. |
| WoW Forever | `CharacterFrame` | Checked window | `ToggleCharacter("PaperDollFrame")` | Opens with 5 named controls, closes and opens again at level 10. | The artwork, the place on the screen and the answers of a live server have no proof. |
| WoW Forever | `ChatFrame1` | Checked window | `print(text), a CHAT_MSG event or ChatFrame_OpenChat(text)` | Tested flow at level 10. Opens with 4 named controls, closes and opens again at level 10. | tests/test_level10_windows.lua checks printing, a filter, the tabs, the edit box and sending. Wrapped lines, scrolling and the fade have no proof. |
| WoW Forever | `ContainerFrame1` | Checked window | `ToggleBackpack()` | Opens with 5 named controls, closes and opens again at level 10. | The artwork, the place on the screen and the answers of a live server have no proof. |
| WoW Forever | `EditModeManagerFrame` | Checked window | `ShowUIPanel(EditModeManagerFrame)` | Tested flow at level 10. Opens with 5 named controls, closes and opens again at level 10. | tests/test_level10_windows.lua checks entering, a selected and moved frame, taking the move back and leaving. Saving a layout and the grid have no proof. |
| WoW Forever | `FriendsFrame` | Checked window | `ToggleFriendsFrame()` | Opens with 5 named controls, closes and opens again at level 10. | The artwork, the place on the screen and the answers of a live server have no proof. |
| WoW Forever | `GameTooltip` | Checked window | `GameTooltip:SetOwner(frame, anchor), a Set method and Show()` | Tested flow at level 10. Opens with 2 named controls, closes and opens again at level 10. | tests/test_level10_tooltip.lua checks the owner, the anchor type, the lines, a comparison, a status bar, hide and reuse. The size, the place beside the owner and the health bar of a unit have no proof (#1133). |
| WoW Forever | `GossipFrame` | Checked window | `ctx.character({gossip={text=…, options={}}})` | Opens with 5 named controls, closes and opens again at level 10. | The artwork, the place on the screen and the answers of a live server have no proof. |
| WoW Forever | `LFGParentFrame` | Partial | `ShowLFGParentFrame() on Forever, LFGVanilla_ShowFrame() on Era` | Opens with 1 named control, closes and opens again at level 10. | A recorded model stands in for Blizzard's XML (#1184). The artwork, the place on the screen and the answers of a live server have no proof. |
| WoW Forever | `PlayerCastingBarFrame` | Checked window | `ctx.character({casting={player={…}}})` | Tested flow at level 10. Opens with 1 named control, closes and opens again at level 10. | tests/test_level10_windows.lua checks a cast, a delay, its end, an interrupt and a channel. The artwork and the time of the fade have no proof. |
| WoW Forever | `PlayerFrame` | Checked window | `ctx.character({player={…}}) or ctx.combat(true)` | Tested flow at level 10. Opens with 5 named controls, closes and opens again at level 10. | tests/test_level10_windows.lua checks health, power, level and combat. The artwork, the rest state and vehicles have no proof. |
| WoW Forever | `QuestFrame` | Checked window | `ctx.character({questgiver={available=…}})` | Opens with 5 named controls, closes and opens again at level 10. | The artwork, the place on the screen and the answers of a live server have no proof. |
| WoW Forever | `SettingsPanel` | Checked window | `Settings.OpenToCategory(id)` | Tested flow at level 9. Opens with 5 named controls, closes and opens again at level 10. | tests/test_level9_settingspanel.lua checks opening by ID, the category list, the rows, a changed value, the tabs, close and reopen. The artwork, the search box and gamepad focus have no proof. Without Blizzard's UI code, Close does not open the game menu. |
| WoW Forever | `UIErrorsFrame` | Checked window | `UI_ERROR_MESSAGE, UI_INFO_MESSAGE or UIErrorsFrame:AddExternalErrorMessage(text)` | Tested flow at level 10. Opens, closes and opens again at level 10. | tests/test_level10_windows.lua checks the text, the colors and an event that an addon takes away. The fade and the place of the lines have no proof. |
| WoW Forever | `WorldMapFrame` | Checked window | `ToggleWorldMap()` | Tested flow at level 10. Opens with 5 named controls, closes and opens again at level 10. | tests/test_level10_windows.lua checks opening, a changed map, the parent map, the canvas and closing with Blizzard's code. The place of the panel, the pins and the art have no proof. |

## All checked windows

Windows below open, show their named controls, close, and reopen at level 10/11 with Blizzard's UI code. Artwork, native screen placement, and live server responses still need the game.

<details>
<summary>Classic Era — 167 checked windows</summary>

| Window | Addon | Trigger | Named controls |
| --- | --- | --- | ---: |
| `AchievementMicroButton` | `Blizzard_MicroMenu` | `AchievementMicroButton:Show()` | 0 |
| `ActionBarActionEventsFrame` | `Blizzard_ActionBar` | `On the screen after the login` | 0 |
| `ActionBarButtonEventsFrame` | `Blizzard_ActionBar` | `On the screen after the login` | 0 |
| `ActionBarController` | `Blizzard_ActionBarController` | `On the screen after the login` | 0 |
| `AddFriendFrame` | `Blizzard_UIPanels_Game` | `AddFriendFrame:Show()` | 13 |
| `AddonList` | `Blizzard_AddOnList` | `ShowUIPanel(AddonList)` | 28 |
| `AlertFrame` | `Blizzard_FrameXML` | `AlertFrame:Show()` | 0 |
| `AutoCompleteBox` | `Blizzard_AutoComplete` | `AutoCompleteBox:Show()` | 6 |
| `BNToastFrame` | `Blizzard_BNet` | `BNToastFrame:Show()` | 2 |
| `BackpackTokenFrame` | `Blizzard_TokenUI` | `On the screen after the login` | 3 |
| `BagsBar` | `Blizzard_MainMenuBarBagButtons` | `On the screen after the login` | 6 |
| `BankFrame` | `Blizzard_UIPanels_Game` | `ctx.state({bank={open=true, [0]={canView=true, tabs={}}}})` | 33 |
| `BasicMessageDialog` | `Blizzard_SharedXML` | `M.open in tests/window_checks.lua` | 2 |
| `BattlefieldFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(BattlefieldFrame)` | 21 |
| `BonusRollFrame` | `Blizzard_UIPanels_Game` | `BonusRollFrame:Show()` | 8 |
| `Boss1TargetFrame` | `Blizzard_UnitFrame` | `M.open in tests/window_checks.lua` | 20 |
| `BuffFrame` | `Blizzard_BuffFrame` | `On the screen after the login` | 7 |
| `ChannelFrame` | `Blizzard_Channels` | `ShowUIPanel(ChannelFrame)` | 24 |
| `CharacterFrame` | `Blizzard_CharacterFrame` | `ToggleCharacter("PaperDollFrame")` | 7 |
| `CharacterFrameTab1` | `Blizzard_CharacterFrame` | `M.open in tests/window_checks.lua` | 0 |
| `CharacterMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 0 |
| `ChatConfigFrame` | `Blizzard_ChatFrame` | `ShowUIPanel(ChatConfigFrame)` | 138 |
| `ChatFrame1` | `Blizzard_ChatFrameBase` | `print(text), a CHAT_MSG event or ChatFrame_OpenChat(text)` | 11 |
| `ChatFrame2` | `Blizzard_ChatFrameBase` | `ChatFrame2:Show()` | 10 |
| `ChatFrame5` | `Blizzard_ChatFrameBase` | `ChatFrame5:Show()` | 10 |
| `ChatFrameChannelButton` | `Blizzard_ChatFrameBase` | `M.open in tests/window_checks.lua` | 0 |
| `ChatFrameMenuButton` | `Blizzard_ChatFrameBase` | `M.open in tests/window_checks.lua` | 0 |
| `CinematicFrame` | `Blizzard_FrameXML` | `ShowUIPanel(CinematicFrame)` | 3 |
| `CollectionsMicroButton` | `Blizzard_MicroMenu` | `CollectionsMicroButton:Show()` | 0 |
| `ComboFrame` | `Blizzard_UnitFrame` | `M.open in tests/window_checks.lua` | 5 |
| `CommunitiesAvatarPickerDialog` | `Blizzard_Communities` | `CommunitiesAvatarPickerDialog:Show()` | 12 |
| `CommunitiesFrame` | `Blizzard_Communities` | `ShowUIPanel(CommunitiesFrame)` | 363 |
| `CommunitiesGuildLogFrame` | `Blizzard_Communities` | `ShowUIPanel(CommunitiesGuildLogFrame)` | 6 |
| `CommunitiesGuildNewsFiltersFrame` | `Blizzard_Communities` | `ShowUIPanel(CommunitiesGuildNewsFiltersFrame)` | 8 |
| `CommunitiesSettingsDialog` | `Blizzard_Communities` | `CommunitiesSettingsDialog:Show()` | 25 |
| `CommunitiesTicketManagerDialog` | `Blizzard_Communities` | `CommunitiesTicketManagerDialog:Show()` | 19 |
| `CompactPartyFrame` | `Blizzard_UnitFrame` | `CompactPartyFrame:Show()` | 0 |
| `CompactRaidFrameContainer` | `Blizzard_CompactRaidFrames` | `M.open in tests/window_checks.lua` | 1 |
| `CompactRaidFrameManager` | `Blizzard_CompactRaidFrames` | `M.open in tests/window_checks.lua` | 28 |
| `ContainerFrame1` | `Blizzard_UIPanels_Game` | `ToggleBackpack()` | 81 |
| `CreateChannelPopup` | `Blizzard_Channels` | `CreateChannelPopup:Show()` | 6 |
| `DebuffFrame` | `Blizzard_BuffFrame` | `On the screen after the login` | 19 |
| `DeveloperConsole` | `Blizzard_Console` | `DeveloperConsole:Show()` | 20 |
| `DressUpFrame` | `Blizzard_CharacterFrame` | `ShowUIPanel(DressUpFrame)` | 11 |
| `DropDownList1` | `Blizzard_SharedXML` | `M.open in tests/window_checks.lua` | 35 |
| `DurabilityFrame` | `Blizzard_DurabilityFrame` | `DurabilityFrame:Show()` | 0 |
| `EJMicroButton` | `Blizzard_MicroMenu` | `EJMicroButton:Show()` | 0 |
| `EditModeManagerFrame` | `Blizzard_EditMode` | `ShowUIPanel(EditModeManagerFrame)` | 90 |
| `EditModeSystemSettingsDialog` | `Blizzard_EditMode` | `EditModeSystemSettingsDialog:Show()` | 6 |
| `EmbeddedItemTooltip` | `Blizzard_GameTooltip` | `M.open in tests/window_checks.lua` | 5 |
| `ExtraAbilityContainer` | `Blizzard_UIPanels_Game` | `ExtraAbilityContainer:Show()` | 0 |
| `ExtraActionBarFrame` | `Blizzard_ActionBar` | `ExtraActionBarFrame:Show()` | 4 |
| `FocusFrame` | `Blizzard_UnitFrame` | `FocusFrame:Show()` | 20 |
| `FriendsFrame` | `Blizzard_UIPanels_Game` | `ToggleFriendsFrame()` | 156 |
| `FriendsFriendsFrame` | `Blizzard_UIPanels_Game` | `FriendsFriendsFrame:Show()` | 23 |
| `GameMenuFrame` | `Blizzard_GameMenu` | `ShowUIPanel(GameMenuFrame)` | 5 |
| `GameTimeFrame` | `Blizzard_Minimap` | `On the screen after the login` | 0 |
| `GameTooltip` | `Blizzard_GameTooltip` | `GameTooltip:SetOwner(frame, anchor), a Set method and Show()` | 2 |
| `GeneralDockManager` | `Blizzard_ChatFrameBase` | `On the screen after the login` | 5 |
| `GossipFrame` | `Blizzard_UIPanels_Game` | `ctx.character({gossip={text=…, options={}}})` | 19 |
| `GroupLootContainer` | `Blizzard_UIPanels_Game` | `GroupLootContainer:Show()` | 0 |
| `GuildMicroButton` | `Blizzard_MicroMenu` | `GuildMicroButton:Show()` | 1 |
| `GuildRegistrarFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(GuildRegistrarFrame)` | 25 |
| `HelpFrame` | `Blizzard_HelpFrame` | `ShowUIPanel(HelpFrame)` | 7 |
| `HelpMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 0 |
| `HelpOpenWebTicketButton` | `Blizzard_HelpFrame` | `HelpOpenWebTicketButton:Show()` | 0 |
| `HonorFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 14 |
| `ItemRefShoppingTooltip1` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 1 |
| `ItemRefShoppingTooltip2` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 1 |
| `ItemRefTooltip` | `Blizzard_UIPanels_Game` | `ItemRefTooltip:Show()` | 3 |
| `ItemTextFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(ItemTextFrame)` | 15 |
| `LFGMicroButton` | `Blizzard_MicroMenu` | `LFGMicroButton:Show()` | 0 |
| `LFGMinimapFrame` | `Blizzard_GroupFinder` | `LFGMinimapFrame:Show()` | 1 |
| `LootFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(LootFrame)` | 12 |
| `LootHistoryFrame` | `Blizzard_FrameXML` | `LootHistoryFrame:Show()` | 9 |
| `MainActionBar` | `Blizzard_ActionBar` | `On the screen after the login` | 4 |
| `MainMenuBar` | `Blizzard_ActionBar` | `On the screen after the login` | 4 |
| `MainMenuBarVehicleLeaveButton` | `Blizzard_ActionBar` | `MainMenuBarVehicleLeaveButton:Show()` | 0 |
| `MainMenuMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 0 |
| `MapQuestInfoRewardsFrame` | `Blizzard_UIPanels_Game` | `MapQuestInfoRewardsFrame:Show()` | 8 |
| `MasterLooterFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 3 |
| `MicroButtonAndBagsBar` | `Blizzard_MicroMenu` | `On the screen after the login` | 0 |
| `MicroMenu` | `Blizzard_MicroMenu` | `On the screen after the login` | 0 |
| `MicroMenuContainer` | `Blizzard_MicroMenu` | `On the screen after the login` | 0 |
| `MiniMapTracking` | `Blizzard_Minimap` | `MiniMapTracking:Show()` | 0 |
| `MinimapCluster` | `Blizzard_Minimap` | `On the screen after the login` | 13 |
| `MovieFrame` | `Blizzard_FrameXML` | `MovieFrame:Show()` | 5 |
| `MultiBar5` | `Blizzard_ActionBar` | `MultiBar5:Show()` | 0 |
| `MultiBar6` | `Blizzard_ActionBar` | `MultiBar6:Show()` | 0 |
| `MultiBar7` | `Blizzard_ActionBar` | `MultiBar7:Show()` | 0 |
| `MultiBarBottomLeft` | `Blizzard_ActionBar` | `MultiBarBottomLeft:Show()` | 0 |
| `MultiBarBottomRight` | `Blizzard_ActionBar` | `MultiBarBottomRight:Show()` | 0 |
| `MultiBarLeft` | `Blizzard_ActionBar` | `MultiBarLeft:Show()` | 0 |
| `MultiBarRight` | `Blizzard_ActionBar` | `MultiBarRight:Show()` | 0 |
| `NamePlateDriverFrame` | `Blizzard_NamePlates` | `On the screen after the login` | 0 |
| `OpacityFrame` | `Blizzard_FrameXML` | `OpacityFrame:Show()` | 1 |
| `OpenMailFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(OpenMailFrame)` | 56 |
| `OverlayPlayerCastingBarFrame` | `Blizzard_UIPanels_Game` | `OverlayPlayerCastingBarFrame:Show()` | 0 |
| `OverrideActionBar` | `Blizzard_OverrideActionBar` | `OverrideActionBar:Show()` | 38 |
| `PVPMicroButton` | `Blizzard_MicroMenu` | `PVPMicroButton:Show()` | 0 |
| `PVPReadyDialog` | `Blizzard_GroupFinder` | `On the screen after the login` | 4 |
| `PaperDollFrame` | `Blizzard_CharacterFrame` | `M.open in tests/window_checks.lua` | 76 |
| `PartyFrame` | `Blizzard_UnitFrame` | `On the screen after the login` | 2 |
| `PartyMemberBuffTooltip` | `Blizzard_UnitFrame` | `PartyMemberBuffTooltip:Show()` | 3 |
| `PetActionBar` | `Blizzard_ActionBar` | `PetActionBar:Show()` | 0 |
| `PetBattleQueueReadyFrame` | `Blizzard_StaticPopup_Game` | `PetBattleQueueReadyFrame:Show()` | 2 |
| `PetCastingBarFrame` | `Blizzard_UnitFrame` | `PetCastingBarFrame:Show()` | 0 |
| `PetFrame` | `Blizzard_UnitFrame` | `M.open in tests/window_checks.lua` | 8 |
| `PetPaperDollFrame` | `Blizzard_CharacterFrame` | `M.open in tests/window_checks.lua` | 33 |
| `PetStableFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(PetStableFrame)` | 19 |
| `PetitionFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(PetitionFrame)` | 17 |
| `PlayerCastingBarFrame` | `Blizzard_UIPanels_Game` | `ctx.character({casting={player={…}}})` | 0 |
| `PlayerFrame` | `Blizzard_UnitFrame` | `ctx.character({player={…}}) or ctx.combat(true)` | 14 |
| `PlayerPowerBarAlt` | `Blizzard_UnitFrame` | `PlayerPowerBarAlt:Show()` | 9 |
| `PossessActionBar` | `Blizzard_ActionBar` | `PossessActionBar:Show()` | 0 |
| `QuestFrame` | `Blizzard_UIPanels_Game` | `ctx.character({questgiver={available=…}})` | 68 |
| `QuestInfoFrame` | `Blizzard_UIPanels_Game` | `QuestInfoFrame:Show()` | 2 |
| `QuestInfoObjectivesFrame` | `Blizzard_UIPanels_Game` | `QuestInfoObjectivesFrame:Show()` | 0 |
| `QuestInfoRewardsFrame` | `Blizzard_UIPanels_Game` | `QuestInfoRewardsFrame:Show()` | 11 |
| `QuestLogFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(QuestLogFrame)` | 44 |
| `QuestLogMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 0 |
| `QuestTimerFrame` | `Blizzard_QuestTimer` | `M.open in tests/window_checks.lua` | 25 |
| `QuestWatchFrame` | `Blizzard_UIPanels_Game` | `On the screen after the login` | 0 |
| `QueueStatusFrame` | `Blizzard_QueueStatusFrame` | `QueueStatusFrame:Show()` | 1 |
| `RaidBossEmoteFrame` | `Blizzard_FrameXML` | `M.open in tests/window_checks.lua` | 0 |
| `RaidFrame` | `Blizzard_RaidFrame` | `M.open in tests/window_checks.lua` | 16 |
| `RaidWarningFrame` | `Blizzard_FrameXML` | `M.open in tests/window_checks.lua` | 0 |
| `ReadyCheckFrame` | `Blizzard_ReadyCheck` | `ReadyCheckFrame:Show()` | 3 |
| `ReportFrame` | `Blizzard_ReportFrame` | `ReportFrame:Show()` | 8 |
| `ReputationFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 57 |
| `RolePollPopup` | `Blizzard_FrameXML` | `RolePollPopup:Show()` | 9 |
| `ScriptErrorsFrame` | `Blizzard_ScriptErrorsFrame` | `ScriptErrorsFrame:Show()` | 8 |
| `SettingsPanel` | `Blizzard_Settings_Shared` | `Settings.OpenToCategory(id)` | 37 |
| `SettingsTooltip` | `Blizzard_Settings_Shared` | `M.open in tests/window_checks.lua` | 1 |
| `ShoppingTooltip1` | `Blizzard_GameTooltip` | `M.open in tests/window_checks.lua` | 1 |
| `ShoppingTooltip2` | `Blizzard_GameTooltip` | `M.open in tests/window_checks.lua` | 1 |
| `SideDressUpFrame` | `Blizzard_CharacterFrame` | `SideDressUpFrame:Show()` | 7 |
| `SkillFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 51 |
| `SocialsMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 0 |
| `SpellBookFrame` | `Blizzard_UIPanels_Game` | `ToggleSpellBook("spell")` | 57 |
| `SpellBookFrameTabButton2` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 0 |
| `SpellBookSkillLineTab1` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 0 |
| `SpellFlyout` | `Blizzard_ActionBar` | `SpellFlyout:Show()` | 1 |
| `SpellbookMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 0 |
| `StackSplitFrame` | `Blizzard_FrameXML` | `StackSplitFrame:Show()` | 4 |
| `StanceBar` | `Blizzard_ActionBar` | `M.open in tests/window_checks.lua` | 0 |
| `StaticPopup1` | `Blizzard_StaticPopup_Game` | `M.open in tests/window_checks.lua` | 25 |
| `StaticPopup2` | `Blizzard_StaticPopup_Game` | `M.open in tests/window_checks.lua` | 25 |
| `StatusTrackingBarManager` | `Blizzard_ActionBar` | `On the screen after the login` | 2 |
| `StoreMicroButton` | `Blizzard_MicroMenu` | `StoreMicroButton:Show()` | 0 |
| `TabardFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(TabardFrame)` | 42 |
| `TalentMicroButton` | `Blizzard_MicroMenu` | `TalentMicroButton:Show()` | 0 |
| `TargetFrame` | `Blizzard_UnitFrame` | `TargetFrame:Show()` | 20 |
| `TaxiFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 2 |
| `TextToSpeechButtonFrame` | `Blizzard_ChatFrame` | `On the screen after the login` | 1 |
| `TicketStatusFrame` | `Blizzard_HelpFrame` | `TicketStatusFrame:Show()` | 2 |
| `TimerTracker` | `Blizzard_FrameXML` | `On the screen after the login` | 0 |
| `TradeFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(TradeFrame)` | 66 |
| `TutorialFrame` | `Blizzard_FrameXML` | `TutorialFrame:Show()` | 2 |
| `UIErrorsFrame` | `Blizzard_UIErrorsFrame` | `UI_ERROR_MESSAGE, UI_INFO_MESSAGE or UIErrorsFrame:AddExternalErrorMessage(text)` | 0 |
| `UIParent` | `Blizzard_UIParent` | `On the screen after the login` | 5 |
| `UIWidgetBelowMinimapContainerFrame` | `Blizzard_UIWidgets` | `On the screen after the login` | 2 |
| `UIWidgetTopCenterContainerFrame` | `Blizzard_UIWidgets` | `On the screen after the login` | 2 |
| `WorldFrame` | `Blizzard_UIParent` | `On the screen after the login` | 1 |
| `WorldMapFrame` | `Blizzard_WorldMap` | `ToggleWorldMap()` | 15 |
| `WorldMapTooltip` | `Blizzard_WorldMap` | `M.open in tests/window_checks.lua` | 5 |
| `ZoneTextFrame` | `Blizzard_FrameXML` | `M.open in tests/window_checks.lua` | 0 |

</details>

<details>
<summary>WoW Forever — 241 checked windows</summary>

| Window | Addon | Trigger | Named controls |
| --- | --- | --- | ---: |
| `AchievementMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 1 |
| `AchievementObjectiveTracker` | `Blizzard_ObjectiveTracker` | `M.open in tests/window_checks.lua` | 3 |
| `ActionBarActionEventsFrame` | `Blizzard_ActionBar` | `On the screen after the login` | 0 |
| `ActionBarButtonEventsFrame` | `Blizzard_ActionBar` | `On the screen after the login` | 0 |
| `ActionBarController` | `Blizzard_ActionBarController` | `On the screen after the login` | 0 |
| `AddFriendFrame` | `Blizzard_AddFriend` | `AddFriendFrame:Show()` | 20 |
| `AddonCompartmentFrame` | `Blizzard_Minimap` | `AddonCompartmentFrame:RegisterAddon(info) or AddonCompartmentFunc in the TOC, then a click` | 0 |
| `AddonList` | `Blizzard_AddOnList` | `ShowUIPanel(AddonList)` | 32 |
| `AdventureObjectiveTracker` | `Blizzard_ObjectiveTracker` | `M.open in tests/window_checks.lua` | 3 |
| `AlertFrame` | `Blizzard_FrameXML` | `AlertFrame:Show()` | 0 |
| `AlternatePowerBar` | `Blizzard_UnitFrame` | `M.open in tests/window_checks.lua` | 0 |
| `ArcheologyDigsiteProgressBar` | `Blizzard_FrameXML` | `ArcheologyDigsiteProgressBar:Show()` | 1 |
| `AutoCompleteBox` | `Blizzard_AutoComplete` | `AutoCompleteBox:Show()` | 6 |
| `BNToastFrame` | `Blizzard_BNet` | `BNToastFrame:Show()` | 2 |
| `BagItemAutoSortButton` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 0 |
| `BagItemSearchBox` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 1 |
| `BagsBar` | `Blizzard_MainMenuBarBagButtons` | `On the screen after the login` | 9 |
| `BankFrame` | `Blizzard_UIPanels_Game` | `ctx.state({bank={open=true, [0]={canView=true, tabs={}}}})` | 64 |
| `BasicMessageDialog` | `Blizzard_SharedXML` | `M.open in tests/window_checks.lua` | 2 |
| `BattlePetTooltip` | `Blizzard_FrameXML` | `BattlePetTooltip:Show()` | 1 |
| `BonusObjectiveTracker` | `Blizzard_ObjectiveTracker` | `M.open in tests/window_checks.lua` | 3 |
| `BonusRollFrame` | `Blizzard_UIPanels_Game` | `BonusRollFrame:Show()` | 9 |
| `Boss1TargetFrame` | `Blizzard_UnitFrame` | `M.open in tests/window_checks.lua` | 26 |
| `BossBanner` | `Blizzard_FrameXML` | `BossBanner:Show()` | 0 |
| `BossTargetFrameContainer` | `Blizzard_UnitFrame` | `BossTargetFrameContainer:Show()` | 0 |
| `BuffBarCooldownViewer` | `Blizzard_CooldownViewer` | `BuffBarCooldownViewer:Show()` | 0 |
| `BuffFrame` | `Blizzard_BuffFrame` | `On the screen after the login` | 7 |
| `BuffIconCooldownViewer` | `Blizzard_CooldownViewer` | `BuffIconCooldownViewer:Show()` | 0 |
| `CampaignQuestObjectiveTracker` | `Blizzard_ObjectiveTracker` | `M.open in tests/window_checks.lua` | 3 |
| `CatalogShopFrame` | `Blizzard_CatalogShop` | `ShowUIPanel(CatalogShopFrame)` | 132 |
| `ChannelFrame` | `Blizzard_Channels` | `ShowUIPanel(ChannelFrame)` | 29 |
| `CharacterFrame` | `Blizzard_UIPanels_Game` | `ToggleCharacter("PaperDollFrame")` | 46 |
| `CharacterMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 1 |
| `ChatConfigFrame` | `Blizzard_ChatFrame` | `ShowUIPanel(ChatConfigFrame)` | 130 |
| `ChatFrame1` | `Blizzard_ChatFrameBase` | `print(text), a CHAT_MSG event or ChatFrame_OpenChat(text)` | 13 |
| `ChatFrame2` | `Blizzard_ChatFrameBase` | `ChatFrame2:Show()` | 12 |
| `ChatFrame5` | `Blizzard_ChatFrameBase` | `ChatFrame5:Show()` | 12 |
| `ChatFrameChannelButton` | `Blizzard_ChatFrame` | `M.open in tests/window_checks.lua` | 0 |
| `ChatFrameMenuButton` | `Blizzard_ChatFrameBase` | `M.open in tests/window_checks.lua` | 0 |
| `ChatFrameToggleVoiceDeafenButton` | `Blizzard_ChatFrame` | `ChatFrameToggleVoiceDeafenButton:Show()` | 0 |
| `ChatFrameToggleVoiceMuteButton` | `Blizzard_ChatFrame` | `ChatFrameToggleVoiceMuteButton:Show()` | 0 |
| `CinematicFrame` | `Blizzard_FrameXML` | `ShowUIPanel(CinematicFrame)` | 3 |
| `ClassNameplateManaBarFrame` | `Blizzard_NamePlates` | `ClassNameplateManaBarFrame:Show()` | 5 |
| `ComboFrame` | `Blizzard_UnitFrame` | `M.open in tests/window_checks.lua` | 0 |
| `CommunitiesAvatarPickerDialog` | `Blizzard_Communities` | `CommunitiesAvatarPickerDialog:Show()` | 16 |
| `CommunitiesFrame` | `Blizzard_Communities` | `ShowUIPanel(CommunitiesFrame)` | 385 |
| `CommunitiesGuildLogFrame` | `Blizzard_Communities` | `ShowUIPanel(CommunitiesGuildLogFrame)` | 6 |
| `CommunitiesGuildNewsFiltersFrame` | `Blizzard_Communities` | `ShowUIPanel(CommunitiesGuildNewsFiltersFrame)` | 8 |
| `CommunitiesSettingsDialog` | `Blizzard_Communities` | `CommunitiesSettingsDialog:Show()` | 29 |
| `CommunitiesTicketManagerDialog` | `Blizzard_Communities` | `CommunitiesTicketManagerDialog:Show()` | 23 |
| `CompactPartyFrame` | `Blizzard_UnitFrame` | `CompactPartyFrame:Show()` | 0 |
| `CompactRaidFrameContainer` | `Blizzard_CompactRaidFrames` | `M.open in tests/window_checks.lua` | 1 |
| `CompactRaidFrameManager` | `Blizzard_CompactRaidFrames` | `M.open in tests/window_checks.lua` | 32 |
| `ContainerFrame1` | `Blizzard_UIPanels_Game` | `ToggleBackpack()` | 16 |
| `ContainerFrameCombinedBags` | `Blizzard_UIPanels_Game` | `ContainerFrameCombinedBags:Show()` | 17 |
| `CooldownViewerImportLayoutDialog` | `Blizzard_CooldownViewer` | `CooldownViewerImportLayoutDialog:Show()` | 10 |
| `CooldownViewerLayoutDialog` | `Blizzard_CooldownViewer` | `CooldownViewerLayoutDialog:Show()` | 8 |
| `CooldownViewerSettings` | `Blizzard_CooldownViewer` | `ShowUIPanel(CooldownViewerSettings)` | 25 |
| `CooldownViewerSettingsEditAlert` | `Blizzard_CooldownViewer` | `M.open in tests/window_checks.lua` | 7 |
| `CreateChannelPopup` | `Blizzard_Channels` | `CreateChannelPopup:Show()` | 12 |
| `CurrencyTransferMenu` | `Blizzard_TokenUI` | `M.open in tests/window_checks.lua` | 26 |
| `DamageMeter` | `Blizzard_DamageMeter` | `DamageMeter:Show()` | 1 |
| `DebuffFrame` | `Blizzard_BuffFrame` | `On the screen after the login` | 19 |
| `DelvesCompanionAbilityListFrame` | `Blizzard_DelvesCompanionConfiguration` | `ShowUIPanel(DelvesCompanionAbilityListFrame)` | 17 |
| `DelvesCompanionConfigurationFrame` | `Blizzard_DelvesCompanionConfiguration` | `ShowUIPanel(DelvesCompanionConfigurationFrame)` | 37 |
| `DeveloperConsole` | `Blizzard_Console` | `DeveloperConsole:Show()` | 20 |
| `DressUpFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(DressUpFrame)` | 37 |
| `DropDownList1` | `Blizzard_SharedXML` | `M.open in tests/window_checks.lua` | 8 |
| `DurabilityFrame` | `Blizzard_DurabilityFrame` | `DurabilityFrame:Show()` | 0 |
| `EJMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 1 |
| `EditModeManagerFrame` | `Blizzard_EditMode` | `ShowUIPanel(EditModeManagerFrame)` | 98 |
| `EditModeSystemSettingsDialog` | `Blizzard_EditMode` | `EditModeSystemSettingsDialog:Show()` | 6 |
| `EmbeddedItemTooltip` | `Blizzard_GameTooltip` | `M.open in tests/window_checks.lua` | 8 |
| `EncounterBar` | `Blizzard_UnitFrame` | `On the screen after the login` | 0 |
| `EquipmentFlyoutFrame` | `Blizzard_FrameXML` | `M.open in tests/window_checks.lua` | 8 |
| `EssentialCooldownViewer` | `Blizzard_CooldownViewer` | `EssentialCooldownViewer:Show()` | 0 |
| `EventToastManagerFrame` | `Blizzard_FrameXML` | `EventToastManagerFrame:Show()` | 1 |
| `ExternalDefensivesFrame` | `Blizzard_BuffFrame` | `ExternalDefensivesFrame:Show()` | 1 |
| `ExtraAbilityContainer` | `Blizzard_UIPanels_Game` | `ExtraAbilityContainer:Show()` | 0 |
| `ExtraActionBarFrame` | `Blizzard_ActionBar` | `ExtraActionBarFrame:Show()` | 12 |
| `FloatingBattlePetTooltip` | `Blizzard_FrameXML` | `FloatingBattlePetTooltip:Show()` | 3 |
| `FloatingGarrisonFollowerAbilityTooltip` | `Blizzard_GarrisonBase` | `FloatingGarrisonFollowerAbilityTooltip:Show()` | 2 |
| `FloatingGarrisonFollowerTooltip` | `Blizzard_GarrisonBase` | `FloatingGarrisonFollowerTooltip:Show()` | 3 |
| `FloatingGarrisonMissionTooltip` | `Blizzard_GarrisonBase` | `FloatingGarrisonMissionTooltip:Show()` | 2 |
| `FloatingGarrisonShipyardFollowerTooltip` | `Blizzard_GarrisonBase` | `FloatingGarrisonShipyardFollowerTooltip:Show()` | 6 |
| `FloatingPetBattleAbilityTooltip` | `Blizzard_FrameXML` | `FloatingPetBattleAbilityTooltip:Show()` | 2 |
| `FocusFrame` | `Blizzard_UnitFrame` | `FocusFrame:Show()` | 26 |
| `FriendsFrame` | `Blizzard_FriendsFrame` | `ToggleFriendsFrame()` | 74 |
| `FriendsFriendsFrame` | `Blizzard_FriendsFrame` | `FriendsFriendsFrame:Show()` | 16 |
| `GameMenuFrame` | `Blizzard_GameMenu` | `ShowUIPanel(GameMenuFrame)` | 9 |
| `GameTimeFrame` | `Blizzard_Minimap` | `On the screen after the login` | 0 |
| `GameTooltip` | `Blizzard_GameTooltip` | `GameTooltip:SetOwner(frame, anchor), a Set method and Show()` | 8 |
| `GameTooltipDefaultContainer` | `Blizzard_GameTooltip` | `GameTooltipDefaultContainer:Show()` | 0 |
| `GarrisonFollowerAbilityTooltip` | `Blizzard_GarrisonBase` | `GarrisonFollowerAbilityTooltip:Show()` | 1 |
| `GarrisonFollowerAbilityWithoutCountersTooltip` | `Blizzard_GarrisonBase` | `GarrisonFollowerAbilityWithoutCountersTooltip:Show()` | 1 |
| `GarrisonFollowerMissionAbilityWithoutCountersTooltip` | `Blizzard_GarrisonBase` | `GarrisonFollowerMissionAbilityWithoutCountersTooltip:Show()` | 1 |
| `GarrisonFollowerTooltip` | `Blizzard_GarrisonBase` | `GarrisonFollowerTooltip:Show()` | 2 |
| `GarrisonShipyardFollowerTooltip` | `Blizzard_GarrisonBase` | `GarrisonShipyardFollowerTooltip:Show()` | 5 |
| `GearManagerPopupFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 20 |
| `GeneralDockManager` | `Blizzard_ChatFrameBase` | `On the screen after the login` | 7 |
| `GhostFrame` | `Blizzard_FrameXML` | `GhostFrame:Show()` | 1 |
| `GossipFrame` | `Blizzard_UIPanels_Game` | `ctx.character({gossip={text=…, options={}}})` | 22 |
| `GroupBuffFilterEditVisualAlert` | `Blizzard_CooldownViewer` | `M.open in tests/window_checks.lua` | 5 |
| `GroupLootContainer` | `Blizzard_UIPanels_Game` | `GroupLootContainer:Show()` | 0 |
| `GroupLootFrame1` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 12 |
| `GroupLootHistoryFrame` | `Blizzard_FrameXML` | `GroupLootHistoryFrame:Show()` | 29 |
| `GuildInviteFrame` | `Blizzard_FrameXML` | `GuildInviteFrame:Show()` | 7 |
| `GuildMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 1 |
| `GuildRegistrarFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(GuildRegistrarFrame)` | 28 |
| `HelpFrame` | `Blizzard_HelpFrame` | `ShowUIPanel(HelpFrame)` | 11 |
| `HelpMicroButton` | `Blizzard_MicroMenu` | `HelpMicroButton:Show()` | 1 |
| `HelpOpenWebTicketButton` | `Blizzard_HelpFrame` | `HelpOpenWebTicketButton:Show()` | 0 |
| `InitiativeTasksObjectiveTracker` | `Blizzard_ObjectiveTracker` | `M.open in tests/window_checks.lua` | 3 |
| `ItemRefShoppingTooltip1` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 2 |
| `ItemRefShoppingTooltip2` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 2 |
| `ItemRefTooltip` | `Blizzard_UIPanels_Game` | `ItemRefTooltip:Show()` | 3 |
| `ItemTextFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(ItemTextFrame)` | 18 |
| `LFDMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 1 |
| `LFGInvitePopup` | `Blizzard_LFGUtil` | `M.open in tests/window_checks.lua` | 15 |
| `LootFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(LootFrame)` | 17 |
| `LossOfControlFrame` | `Blizzard_FrameXML` | `M.open in tests/window_checks.lua` | 2 |
| `MainActionBar` | `Blizzard_ActionBar` | `On the screen after the login` | 6 |
| `MainMenuBarVehicleLeaveButton` | `Blizzard_ActionBar` | `MainMenuBarVehicleLeaveButton:Show()` | 0 |
| `MainMenuMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 1 |
| `MapQuestInfoRewardsFrame` | `Blizzard_UIPanels_Game` | `MapQuestInfoRewardsFrame:Show()` | 9 |
| `MasterLooterFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 10 |
| `MicroButtonAndBagsBar` | `Blizzard_MicroMenu` | `On the screen after the login` | 0 |
| `MicroMenu` | `Blizzard_MicroMenu` | `On the screen after the login` | 0 |
| `MicroMenuContainer` | `Blizzard_MicroMenu` | `On the screen after the login` | 0 |
| `MinimapCluster` | `Blizzard_Minimap` | `On the screen after the login` | 17 |
| `MirrorTimerContainer` | `Blizzard_MirrorTimer` | `M.open in tests/window_checks.lua` | 0 |
| `MonthlyActivitiesObjectiveTracker` | `Blizzard_ObjectiveTracker` | `M.open in tests/window_checks.lua` | 3 |
| `MovieFrame` | `Blizzard_FrameXML` | `MovieFrame:Show()` | 7 |
| `MultiBar5` | `Blizzard_ActionBar` | `MultiBar5:Show()` | 0 |
| `MultiBar6` | `Blizzard_ActionBar` | `MultiBar6:Show()` | 0 |
| `MultiBar7` | `Blizzard_ActionBar` | `MultiBar7:Show()` | 0 |
| `MultiBarBottomLeft` | `Blizzard_ActionBar` | `MultiBarBottomLeft:Show()` | 0 |
| `MultiBarBottomRight` | `Blizzard_ActionBar` | `MultiBarBottomRight:Show()` | 0 |
| `MultiBarLeft` | `Blizzard_ActionBar` | `MultiBarLeft:Show()` | 0 |
| `MultiBarRight` | `Blizzard_ActionBar` | `MultiBarRight:Show()` | 0 |
| `MultiCastActionBarFrame` | `Blizzard_ActionBar` | `MultiCastActionBarFrame:Show()` | 207 |
| `NamePlateDriverFrame` | `Blizzard_NamePlates` | `On the screen after the login` | 0 |
| `ObjectiveTrackerFrame` | `Blizzard_ObjectiveTracker` | `M.open in tests/window_checks.lua` | 4 |
| `OpacityFrame` | `Blizzard_ColorPickerFrame` | `OpacityFrame:Show()` | 2 |
| `OpenMailFrame` | `Blizzard_MailFrame` | `ShowUIPanel(OpenMailFrame)` | 63 |
| `OverlayPlayerCastingBarFrame` | `Blizzard_UIPanels_Game` | `OverlayPlayerCastingBarFrame:Show()` | 0 |
| `OverrideActionBar` | `Blizzard_OverrideActionBar` | `OverrideActionBar:Show()` | 92 |
| `PVPMatchResults` | `Blizzard_PVPMatch` | `ShowUIPanel(PVPMatchResults)` | 22 |
| `PVPMatchScoreboard` | `Blizzard_PVPMatch` | `ShowUIPanel(PVPMatchScoreboard)` | 19 |
| `PVPRankFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 19 |
| `PVPReadyDialog` | `Blizzard_LFGUtil` | `PVPReadyDialog:Show()` | 10 |
| `PaperDollFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 243 |
| `PartyFrame` | `Blizzard_UnitFrame` | `On the screen after the login` | 2 |
| `PersonalResourceDisplayFrame` | `Blizzard_PersonalResourceDisplay` | `PersonalResourceDisplayFrame:Show()` | 10 |
| `PetActionBar` | `Blizzard_ActionBar` | `PetActionBar:Show()` | 0 |
| `PetBattleFrame` | `Blizzard_PetBattleUI` | `PetBattleFrame:Show()` | 34 |
| `PetBattlePrimaryAbilityTooltip` | `Blizzard_PetBattleUI` | `PetBattlePrimaryAbilityTooltip:Show()` | 1 |
| `PetBattlePrimaryUnitTooltip` | `Blizzard_PetBattleUI` | `PetBattlePrimaryUnitTooltip:Show()` | 3 |
| `PetBattleQueueReadyFrame` | `Blizzard_StaticPopup_Game` | `PetBattleQueueReadyFrame:Show()` | 3 |
| `PetCastingBarFrame` | `Blizzard_UnitFrame` | `PetCastingBarFrame:Show()` | 0 |
| `PetFrame` | `Blizzard_UnitFrame` | `M.open in tests/window_checks.lua` | 8 |
| `PetStableFrame` | `Blizzard_StableUI` | `ShowUIPanel(PetStableFrame)` | 36 |
| `PetitionFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(PetitionFrame)` | 20 |
| `PlayerCastingBarFrame` | `Blizzard_UIPanels_Game` | `ctx.character({casting={player={…}}})` | 0 |
| `PlayerFrame` | `Blizzard_UnitFrame` | `ctx.character({player={…}}) or ctx.combat(true)` | 26 |
| `PlayerPowerBarAlt` | `Blizzard_UnitFrame` | `PlayerPowerBarAlt:Show()` | 9 |
| `PossessActionBar` | `Blizzard_ActionBar` | `PossessActionBar:Show()` | 0 |
| `ProfessionMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 1 |
| `QuestFrame` | `Blizzard_UIPanels_Game` | `ctx.character({questgiver={available=…}})` | 41 |
| `QuestInfoFrame` | `Blizzard_UIPanels_Game` | `QuestInfoFrame:Show()` | 2 |
| `QuestInfoObjectivesFrame` | `Blizzard_UIPanels_Game` | `QuestInfoObjectivesFrame:Show()` | 0 |
| `QuestInfoRewardsFrame` | `Blizzard_UIPanels_Game` | `QuestInfoRewardsFrame:Show()` | 12 |
| `QuestLogMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 1 |
| `QuestLogPopupDetailFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(QuestLogPopupDetailFrame)` | 16 |
| `QuestMapFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 56 |
| `QuestModelScene` | `Blizzard_UIPanels_Game` | `QuestModelScene:Show()` | 4 |
| `QuestObjectiveTracker` | `Blizzard_ObjectiveTracker` | `M.open in tests/window_checks.lua` | 3 |
| `QuestTimerFrame` | `Blizzard_QuestTimer` | `M.open in tests/window_checks.lua` | 2 |
| `QueueStatusButton` | `Blizzard_QueueStatusFrame` | `QueueStatusButton:Show()` | 10 |
| `QueueStatusFrame` | `Blizzard_QueueStatusFrame` | `QueueStatusFrame:Show()` | 1 |
| `QuickJoinFrame` | `Blizzard_QuickJoin` | `M.open in tests/window_checks.lua` | 10 |
| `QuickJoinToastButton` | `Blizzard_QuickJoin` | `On the screen after the login` | 2 |
| `RaidFrame` | `Blizzard_RaidFrame` | `M.open in tests/window_checks.lua` | 33 |
| `RaidWarningFrame` | `Blizzard_RaidWarning` | `M.open in tests/window_checks.lua` | 0 |
| `ReadyCheckFrame` | `Blizzard_FrameXML` | `ReadyCheckFrame:Show()` | 10 |
| `RecruitAFriendFrame` | `Blizzard_RecruitAFriend` | `M.open in tests/window_checks.lua` | 27 |
| `RecruitAFriendRecruitmentFrame` | `Blizzard_RecruitAFriend` | `RecruitAFriendRecruitmentFrame:Show()` | 4 |
| `RecruitAFriendRewardsFrame` | `Blizzard_RecruitAFriend` | `RecruitAFriendRewardsFrame:Show()` | 7 |
| `ReportFrame` | `Blizzard_ReportFrame` | `ReportFrame:Show()` | 8 |
| `ReputationFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 32 |
| `RolePollPopup` | `Blizzard_FrameXML` | `RolePollPopup:Show()` | 13 |
| `ScenarioObjectiveTracker` | `Blizzard_ObjectiveTracker` | `M.open in tests/window_checks.lua` | 36 |
| `ScriptErrorsFrame` | `Blizzard_ScriptErrorsFrame` | `ScriptErrorsFrame:Show()` | 12 |
| `SettingsPanel` | `Blizzard_Settings_Shared` | `Settings.OpenToCategory(id)` | 38 |
| `SettingsTooltip` | `Blizzard_Settings_Shared` | `M.open in tests/window_checks.lua` | 1 |
| `ShoppingTooltip1` | `Blizzard_GameTooltip` | `M.open in tests/window_checks.lua` | 2 |
| `ShoppingTooltip2` | `Blizzard_GameTooltip` | `M.open in tests/window_checks.lua` | 2 |
| `SideDressUpFrame` | `Blizzard_UIPanels_Game` | `SideDressUpFrame:Show()` | 9 |
| `SkillsFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 25 |
| `SmartNavigation` | `Blizzard_GamepadSmartNavigation` | `SmartNavigation:Show()` | 2 |
| `SocialUIFrame` | `Blizzard_SocialUI` | `M.open in tests/window_checks.lua` | 46 |
| `SpellActivationOverlayFrame` | `Blizzard_FrameXML` | `On the screen after the login` | 0 |
| `SpellFlyout` | `Blizzard_ActionBar` | `SpellFlyout:Show()` | 1 |
| `SpellbookMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 1 |
| `SplashFrame` | `Blizzard_SplashFrame` | `SplashFrame:Show()` | 6 |
| `StackSplitFrame` | `Blizzard_FrameXML` | `StackSplitFrame:Show()` | 8 |
| `StanceBar` | `Blizzard_ActionBar` | `M.open in tests/window_checks.lua` | 0 |
| `StaticPopup1` | `Blizzard_StaticPopup_Game` | `M.open in tests/window_checks.lua` | 29 |
| `StaticPopup2` | `Blizzard_StaticPopup_Game` | `M.open in tests/window_checks.lua` | 29 |
| `StatisticsFrame` | `Blizzard_Statistics` | `M.open in tests/window_checks.lua` | 9 |
| `StatusTrackingBarManager` | `Blizzard_StatusTrackingBar` | `On the screen after the login` | 2 |
| `StoreMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 1 |
| `SuperTrackedFrame` | `Blizzard_QuestNavigation` | `M.open in tests/window_checks.lua` | 0 |
| `SwingTimerMainHandFrame` | `Blizzard_SwingTimer` | `SwingTimerMainHandFrame:Show()` | 1 |
| `SwingTimerOffHandFrame` | `Blizzard_SwingTimer` | `SwingTimerOffHandFrame:Show()` | 1 |
| `SwingTimerRangedFrame` | `Blizzard_SwingTimer` | `SwingTimerRangedFrame:Show()` | 1 |
| `TabardFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(TabardFrame)` | 44 |
| `TalentMicroButton` | `Blizzard_MicroMenu` | `On the screen after the login` | 1 |
| `TalkingHeadFrame` | `Blizzard_FrameXML` | `TalkingHeadFrame:Show()` | 8 |
| `TargetFrame` | `Blizzard_UnitFrame` | `TargetFrame:Show()` | 26 |
| `TaxiFrame` | `Blizzard_UIPanels_Game` | `M.open in tests/window_checks.lua` | 2 |
| `TextToSpeechButtonFrame` | `Blizzard_ChatFrame` | `On the screen after the login` | 1 |
| `TicketStatusFrame` | `Blizzard_HelpFrame` | `TicketStatusFrame:Show()` | 2 |
| `TimerTracker` | `Blizzard_FrameXML` | `On the screen after the login` | 0 |
| `TokenFrame` | `Blizzard_TokenUI` | `M.open in tests/window_checks.lua` | 10 |
| `TotemFrame` | `Blizzard_UnitFrame` | `TotemFrame:Show()` | 0 |
| `TradeFrame` | `Blizzard_UIPanels_Game` | `ShowUIPanel(TradeFrame)` | 70 |
| `TransmogAndMountDressupFrame` | `Blizzard_UIPanels_Game` | `TransmogAndMountDressupFrame:Show()` | 2 |
| `TutorialFrame` | `Blizzard_FrameXML` | `TutorialFrame:Show()` | 9 |
| `TutorialSingleKey_Frame` | `Blizzard_TutorialManager` | `TutorialSingleKey_Frame:Show()` | 2 |
| `UIErrorsFrame` | `Blizzard_UIErrorsFrame` | `UI_ERROR_MESSAGE, UI_INFO_MESSAGE or UIErrorsFrame:AddExternalErrorMessage(text)` | 0 |
| `UIWidgetBelowMinimapContainerFrame` | `Blizzard_UIWidgets` | `On the screen after the login` | 2 |
| `UIWidgetObjectiveTracker` | `Blizzard_ObjectiveTracker` | `M.open in tests/window_checks.lua` | 4 |
| `UIWidgetPowerBarContainerFrame` | `Blizzard_UIWidgets` | `On the screen after the login` | 2 |
| `UIWidgetTopCenterContainerFrame` | `Blizzard_UIWidgets` | `On the screen after the login` | 2 |
| `UtilityCooldownViewer` | `Blizzard_CooldownViewer` | `UtilityCooldownViewer:Show()` | 0 |
| `VehicleSeatIndicator` | `Blizzard_UIPanels_Game` | `VehicleSeatIndicator:Show()` | 0 |
| `WorldMapFrame` | `Blizzard_WorldMap` | `ToggleWorldMap()` | 18 |
| `WorldQuestObjectiveTracker` | `Blizzard_ObjectiveTracker` | `M.open in tests/window_checks.lua` | 3 |
| `ZoneAbilityFrame` | `Blizzard_ZoneAbility` | `ZoneAbilityFrame:Show()` | 1 |
| `ZoneTextFrame` | `Blizzard_FrameXML` | `M.open in tests/window_checks.lua` | 0 |

</details>

## Full local searchable inventory

GitHub renders raw HTML files as source text, so this Markdown page covers the reviewed windows and triggers directly. To search all frames, filter by addon family or load path, inspect `Dialog model`, `Partial`, `Unknown`, and `Off track` entries, or export JSON, open `docs/stock-windows.html` locally in a browser from a repository checkout or unpacked toolkit.
