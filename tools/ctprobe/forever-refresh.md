# Forever calibration on 1.60.1 builds 71346 and 71427

This is the collection guide for [#900](https://github.com/NullStatBonus/wow-checkthat/issues/900). The 71427 calibration set is complete. Keep the saved file private. Skip any group already captured on this build. RowCheck, the behavior trace and the inventory check are separate from the 89 calibration groups.

For a values refresh, save a backup first. After the four numbered parts, use `/ctp values refresh` on the same account. Stand still outside combat. Wait for `values refresh: done`, then `/reload`. The scan pauses during combat. If an earlier save has no eligible history, the command reports no more functions. Do not restart part 1 because it replaces this build's values. Native calls can crash the game. For smaller batches use `/ctp values next` and reload after each part. Only saved parts survive a crash.

Build 71427 uses the 71346 item ID list. Each build needs its own readings. Starting an item scan on a different build replaces unfinished progress. Completed readings stay separate.

**Setup** Use the six development folders from this directory. The regular deployment script copies CTProbe alone. The companions supply startup, dependency and reload observations. Keep CheckThat installed for the tick sound. For full coverage use a level 10 character and a level 1 character with your existing bindings. Missing prerequisites leave individual gaps open.

On these builds, `/ctp gaps`, `ct gaps --check` and `ct gaps --preview` group step 12 by command. U1 and S3 use the main character. S4 uses the shallow node check on that character. Only starter and default binding checks need level 1. A collected reading can still fail calibration.

## Two friendly targets on Forever 71427

Use the same save as the earlier target checks. Run `/ctp gaps selection`. Target a friendly NPC with a yellow selection circle and another with a green circle in either order. The current target counts. A yellow enemy you can attack does not count. Try another friendly NPC if the second reading does not appear. After “both readings complete”, type `/reload`. If CTProbe reports a conflict or invalid reading, save and report it. Use `/ctp gaps off` to stop. Repeating the command resumes the saved pair.

This command listens only for target changes. It keeps the first nonplayer friendly observation for each measured reaction pair (5, 4) and (5, 5) in `CTProbeDB.selectionCalibration`. A differing repeat before completion marks the set as conflicting. It does not change the original U6 readings or copy watch diagnostics.

## Two actions on Forever 71427

Enable CheckThat and the updated CTProbe. Import `build/plans/ctprobe-forever.ct`. Start with Macros closed. Open Macros from the game menu and target a friendly NPC with a yellow selection circle that you cannot attack. Either action can come first. Clear an existing target before selecting it again. Skip the selection if no NPC qualifies. The last card checks for Lua errors automatically. End the run before reloading to save. No watch command is needed.

Only the named plan arms the listener. `CTProbeDB.foreverPlan` holds the latest run’s build, run ID, panel observations and yellow selection. Reloading the same run keeps the first accepted observation for each action. Only missing observations remain armed. If Macros already loaded, the panel can pass without a new load event. Only a previously unloaded panel with a recorded load event demonstrates the transition. `CTProbeDB.friendlySelection` keeps the first valid observation for each pair. No panel load call or frame scan runs. The two observations do not complete H4 or W13.

## Short follow-up for friendly targets and chat

Use this only for the outstanding U6 and C7 checks. Keep the current saved data. Enable the updated CTProbe. Use one character and one login. Skip the other sections.

1. Skip this step if U6 is complete. Type `/ctp gaps watch`. If a living friendly NPC with a green selection circle is already selected, watch checks it immediately. Otherwise select one. Look for a U6 message. Each message appears once per watch. If the reading is unavailable, save once and stop trying that target. If you encounter a friendly NPC with a yellow circle that you cannot attack, target it too. Continue if none appears.
2. Skip this step if C7 is complete. Type `/ctp gaps play`. Wait for the C7 message and the play mode confirmation. Stay in play mode until you save. Check that the first chat window shows Say and System messages. Let a normal Say line arrive. Use `/roll` outside a group if SYSTEM is pending. Wait a few seconds for the saved messages. If either stays pending, save once and stop.
3. Type `/reload` to save both checks. No repeat of previous scans is needed.

The reviewer runs `python3 tools/preview_calibration.py /path/to/CTProbe.lua U6 selection 'forever U6'` from the repository root to check `CTProbeDB.friendlySelection[build]` for reaction 5, reverse reaction and selection results. Each reverse reaction and type pair retains one reading. These diagnostics leave the first U6 reading and its calibration status intact. Check C7 in the current build's gap records and review chat diagnostics if a line is missing. The log distinguishes watch and play. For each missing type, the first rejected event reports a reader failure, unreadable text, no visible line, an unreadable line in that frame, a mismatch, multiple possible matches or an exceeded frame limit. A warning does not establish which addon or filter caused the gap. No message body is logged.

## Full refresh

**Before play** install and enable the current CTProbe, CTProbeGameType, CTProbeQuirks, CTProbeDepA, CTProbeDepB and CTProbeLoD folders before login. Keep the CTProbeLoD box checked in the AddOns list for the test character. The game waits to run its code until the companions command requests it. Do not load it manually. Leave unrelated addons off. Use the same character and level for the main session. Older captures used an English client and a level 10 Mage. Keep the level 1 checks separate. Do not start inventory, collect, idle, or a full harvest. Stop on an error or disconnect. Keep the last saved checkpoint.

## Main character

1. Stand outside an instance, solo, out of combat, with no target. Type `/ctp gaps off` to stop any previous scene collection.
2. Type `/ctp gaps baseline`. Stay still until chat reports completion or lists missing groups. This takes about 24 seconds. Combat pauses it. To pause manually, type `/ctp gaps stop`. Repeat the baseline command to resume.
3. Type `/reload` to save.
4. Type `/ctp gaps watch` before playing. Keep this session open while doing the following in any order. A reload ends the watch. Keep the same character and level throughout the watch.

| Check | Player action |
| --- | --- |
| Targets | Target yourself, a living friendly NPC, a dead creature, a red hostile creature, a yellow attackable creature and a living creature already claimed by another player. A reading from a previous build cannot count. |
| Vendors | Visit a vendor without repairs. Visit a repair vendor with damaged gear and a positive repair quote. No purchase is needed. |
| Bank | Open your character bank at a banker. No tab purchase is needed. |
| Loot | Open a nonempty loot window without auto-looting. Close it without taking an item. |
| Conversations | Open a conversation with options, one listing only quests, and one with neither. A vendor choice counts as an option. A separate quest window does not count. The updated probe confirms a quest-only menu in chat. Skip it if unavailable. |
| Breath | Swim below the surface until the breath bar appears. Surface immediately. |
| Reputation | Open Reputation at the top of the list. Leave it open for a second. Keep the existing faction layout. |

**Finish the watch.** Type `/ctp gaps off` and then `/reload` to save. If the character levels up or a scene is unavailable, save what you have. Do not repeat the baseline or watch on another character or level. Duplicate observations can make the result ambiguous.

## Additional scenes for a new build

Skip this section if all seven scenes are already saved on this build. Start with a movable bag item and an empty bag slot. Type `/ctp gaps play`. This replaces the watch. Check the C7 line for the public chat types still missing on this build. The probe briefly inserts a test link into a focused, visible, empty chat box. It removes only the exact test link. If the text changes or a link remains, press Escape. It sends no messages.

1. Pick up the item and put it back in the same slot. Wait six seconds.
2. Move the same item to the empty slot. Leave it there until the probe stops. I10 needs both moves on one character at the same level. If an older probe grouped them together, check the saved events with `ct gaps --preview` before repeating them.
3. Point at the black CTProbe box. It disappears.
4. Open the world map for a second, then close it.
5. Open an empty chat box, wait a second without typing, then press Escape.
6. Use a spell that gives you a helpful effect. Let ordinary say, yell, channel and system messages arrive in the first chat window while you play. CTProbe confirms each new type in memory. Wait for `C7: complete` before reloading if you need all four. If an event has no unique match, check that the first window displays that type. Identical or reformatted lines can stay pending. Let a distinct line arrive in a later frame. If the hook or registration fails, repeat `/ctp gaps play` after login. Do not send test messages.
7. Type `/ctp gaps off` and then `/reload`. You can move the item back now.

## Isolated checks

Run one command at a time outside combat. Save with `/reload` after each result. Do not combine these with other scans.

- `/ctp gaps companions` checks startup and loads CTProbeLoD. Wait for chat. If prompted, reload and run the same command once more. Save again.
- `/ctp gaps character` reads player stats, specialization data and item flags. Keep at least one item in your bags.
- `/ctp gaps read C1` reads the console command list.
- `/ctp gaps read C2` reads the macro icon lists.
- `/ctp gaps catalogs` reads game rules, console variables, maps and atlases.
- `/ctp gaps widgets` checks private test widgets. Leave the UI open until the animation finishes.
- `/ctp gaps helpers` checks Lua functions. It temporarily catches one intentional error and forwards unrelated errors.
- `/ctp gaps contracts` checks frame protection and widget results. Leave the UI alone until the command finishes.
- `/ctp gaps templates` checks template names that the previous build rejected. Wait for completion. Stop if chat reports unexpected creation.
- `/ctp gaps controls` checks a dropdown and three sliders. Close menus before starting. A test menu may flash. Save before opening other menus.
- `/ctp gaps panel` briefly opens and closes a test panel. Close other panels first.
- `/ctp gaps editmode` starts with Edit Mode closed and no active encounter. Open Edit Mode within a minute. Wait for chat to confirm the reading. Close Edit Mode without changing your layout.
- `/ctp gaps cache` checks an unavailable item and two tooltip calls. Wait about six seconds for the result.
- `/ctp gaps tooltip` needs four equipped items, two items in the first 16 backpack slots and a helpful effect on your character. It records line counts, colors, item quality and dispel information. It discards tooltip text and item identities.
- `/ctp gaps timing` measures data requests, tooltip updates and event counts. Stay still for about 22 seconds.
- `/ctp gaps slots` checks cooldowns and spellbook slots. Leave an action slot empty and wait for your Hearthstone cooldown to end. Put the Hearthstone in the first backpack slot before this check. Other items leave the item lookup unmeasured.
- `/ctp gaps links` checks 18 fixed item links. Use a level 10 character. Skip this command if one is unavailable.
- `/ctp gaps read W21` checks private Settings category tables. Leave Settings closed.
- `/ctp gaps read W16` briefly shows and closes a test dialog. Use only with no other dialog open. Leave its buttons alone.
- `/ctp gaps read P7` can play one tick on the Master channel. Run only with CheckThat installed and the volume comfortable.
- `/ctp gaps items` checks 20,294 full item IDs. Chat shows progress every 15 seconds while scanning. Type `/ctp gaps` during the scan to check progress or combat pauses. The count includes saved rows as the probe checks them again. Wait for completion. If it stops for a missing answer, save and resume once. Keep the partial file if it stops again.
- `/ctp gaps nodes` reads only the class tree IDs and node lists. Do not use the deep S4 reader.
- `/ctp gaps read S13` reads tree hashes. Use the same character as the node check after saving its result.
- `/ctp tablekeys` is the separate optional [table-key check](../../docs/maintaining.md#compare-table-key-access) for #864. It does not contribute to the 89 calibration groups.

## Level 1 character

Log in on a level 1 character with CTProbe enabled. Keep the starting spellbook and remain out of combat. Type `/ctp gaps starter` and wait for the result. Reload to save. With default bindings only, type `/ctp gaps bindings`. Skip this if you use custom bindings. Leave existing keys unchanged. Wait for completion and log out to save. The reviewer can use the one account file for both characters.

## Reviewer checklist

The checklist covers all 89 required groups. Three remain under review. The table records what the focused commands can collect. **Rows marked review are excluded from the player run.** Do not invoke those readers as a bulk scan.

| Route | Groups | Evidence boundary |
| --- | --- | --- |
| Character | U1 S3 I14 | Read stats, specializations and item flags on the main character. |
| Individual catalogs | C1 C2 | Console rows and macro icon chunks. Save between commands. |
| Play | U8 U10 I10 C7 W17 W18 W22 | Successful cast, helpful aura, two distinct item moves, public chat shapes, hover, empty chat box and map. |
| Review error handler | H10 | Excluded. Requires an early companion and an invalid error handler trial. |
| Review frame enumeration | W13 | Excluded. Examines all named frames. |
| Baseline | U3 U7 U11 U13 U14 S6 S8 I15 I16 I19 C4 C6 H6 H9 H12 M1 M5 M6 M8 M11 M12 M13 M15 W1 | One synchronous reader per second. H12 needs the pre-login snapshot. |
| Starter | U2 U4 U12 S2 I12 | Level 1 only. Verify restricted values and first spellbook slot. |
| Watch | U6 I3 I7 I9 I13 I18 W6 | Event observations. Keep one loot window together. W6 stores header, subheader and entry order without names. Preserve the current layout. Older captures use a five-row reference. |
| Isolated | I6 S4 S13 | Pinned item list, shallow class node lists and matching hashes. |
| Catalogs | M4 C3 M3 M17 | One reader at a time. Chunked lists read up to 20 entries per frame. |
| Bindings | C5 | Default binding profile on a level 1 character. |
| Timing | M16 T1 T4 P9 | Keep each callback separate. Save before retrying a timeout. |
| Widgets | W7 W11 W10 W9 | Private fonts, buttons, layouts and animation. |
| Companions | H1 H2 H3 H5 H7 | GameType and Quirks startup, DepA and DepB across reload, LoD loaded through its reader twice across reload. |
| Review native loading | H4 | Excluded. Startup observations cannot recover the loader return values for 38 stock addons. Never use a bulk load for this refresh. |
| Slots | U9 S1 S11 | First backpack slot only, no saved GUID. Compare empty action and spellbook results. |
| Links | I20 | Require all 18 samples on a level 10 character. |
| Individual reads | W21 W16 P7 | Private category methods, popup lifecycle and sound result shapes. |
| Helpers | M7 | One marked callback error. Excludes three invalid secure-call targets. |
| Cache | I4 T2 | One failed request and its event sequence, then an uncached link and ID. No invalid bag, unit or spell setters. |
| Tooltip | T3 | Anonymous shapes for equipment, backpack, two fixed spells and the first helpful aura. Additional lines are replay fixtures. |
| Contracts | W19 W23 | Protection tuple and 215 explicit method outcomes across 14 widget types. No restricted snippets, getter discovery or setter trials. |
| Templates | W12 | Only the 53 previously rejected names. One attempt per name with its original type. |
| Controls | W15 | Legacy dropdown lifecycle and slider templates. No global frame count or context menu. |
| Panel | W24 | Left panel state before, during and after display. No chat links or item reference tooltip. |
| Edit Mode | I17 | Closed and open timeline, at most six stock preview events. Replay checks event queries. It cannot prove event creation or cancellation. |

Use `ct gaps --src /path/to/CTProbe.lua --preview` before importing. A saved reading establishes capture only. Verify its build, compare the required scenes and replay current observations independently. Keep raw saves outside Git.
