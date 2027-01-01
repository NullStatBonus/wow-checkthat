# CheckThat — Addon support rubric

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

For overall API coverage and event delivery, see [Offline coverage](coverage.md). This page explains how to assess individual behaviors.

## What a passing test means

A passing test shows that the addon handled the inputs and effects in that test. **If the result depends on an inference, confidence stays PARTIAL.** An author can test both branches now. To claim that the game selects one of them, check the same input and result on that client build.

For a **PARTIAL** test, [choose a fixture, a recording or an in-game check](coverage.md#check-your-addon) based on what the assertion must prove.

This review covers the [original 51 gaps](https://github.com/NullStatBonus/wow-checkthat/issues/974) for **Classic Era 1.15.9.71313** and **Forever 1.60.1.71427**. One row means one client, one name and one behavior. These counts do not measure the whole WoW API or predict a percentage of addons that work.

We rechecked **Forever 1.60.1.71542** against its clean census, event list and pinned UI source. All 27 original decisions and three limited behaviors still apply. This review confirms scope. Native observations retain their original build numbers.

**Forever 1.60.1.71619** has the same generated API documentation and event list as 71542, so the same scope decisions apply. [The build comparison](contracts.md#forever-build-71619) lists what differs. No behavior on this list was observed again on 71619.

| Decision | Classic Era | Forever | Total |
|---|---:|---:|---:|
| Required workflows with conditional tests | 1 | 1 | 2 |
| Deferred native work with conditional tests | 20 | 24 | 44 |
| Explicitly excluded operations | 3 | 2 | 5 |
| Original entries | 24 | 27 | 51 |

**46 of 46 in scope have a conditional test.** Of these, 42 are API or widget models and four simulate unavailable subscriptions. Five operations are excluded. The original list went from 51 to 45 after the exclusions and one Era score model, then to zero without a disposition. All 46 conditional rows still have a native question. Six previously accepted limitations and the separate 1,007 catalog entries stay outside this denominator.

## Decide what to support

1. Pin the client, build, addon context, inputs and expected observable result. Check the census, the loaded Blizzard UI files and relevant CTProbe samples. Reuse the stock provider if it already implements the behavior.
2. Mark a workflow **Required** when a supported addon depends on it, a critical path needs it or a reproducible false pass could hide a fault. Include the negative case that should catch the fault.
3. Mark native work **Deferred** when a callable surface has no established critical dependency. Keep a conditional path where useful. Promote it when a caller, a failing example, a changed feature gate or new client evidence warrants it.
4. Mark a behavior **Excluded** only after an explicit scope decision or positive evidence that it cannot occur in the supported context. Preserve detection and warnings. A silent listener, absent example, other build or unused stock panel alone cannot justify exclusion.
5. Reopen a row when the build, assumption, gate or caller changes. Compare the same action and inputs. Keep conflicting samples and narrow the claim until they agree. Review each client independently.

## Grade the evidence

| Evidence | What it establishes | What to verify next |
|---|---|---|
| Matching client observation | Values, arity, nil positions or event order for the recorded inputs | Repeat the affected path on a new build or different input. |
| Loaded Blizzard Lua | The selected stock source executed that branch | Check its engine calls, protected actions and visible output. |
| Model or simulation | The rule or state transition worked for the tested cases | Compare an independent result and an adverse case. |
| Inferred behavior | A supplied assumption lets an addon exercise a plausible branch | Verify the assumption in the last column below. |
| Author mock | The addon handles a response chosen by the author | Compare the response with an independent source. A matched mock remains conditional for compatibility. |
| Typed default or stub | The addon reached the name and received a fallback | Identify the true input and output before relying on the result. |
| Explicit event injection | A handler processed the supplied payload | Establish registration, native cause, arguments and timing separately. |

**Count progress once** when a focused test exercises the stated behavior, a negative control distinguishes the wrong behavior, and the confidence report retains the limitation. A stub, a mock alone, a proxy API, a call counter or a new test for an already counted row earns no extra progress. Native corroboration requires independent matching evidence for the specific claim. Keep the scenario conditional until that evidence covers every assumption it uses.

For example, both clients returned two numeric zeroes per team while idle. That establishes the idle pair only. A close win and a shutout exercise the score consumer with supplied totals. Both still depend on an unverified match contract.

### Check a Blizzard window

See [Blizzard windows](stock-windows.md) (or open `stock-windows.html` locally for full filtering). A row represents a named candidate on **one client**. The same name can have different evidence on each client. The report counts tested interactions among selected candidates. This percentage says nothing about pixel accuracy or the share of all game APIs covered.

- **Stock host** and **Stock tab** require passing checks against the matching pinned code. Credit covers only the interactions listed. Check fixture values such as costs before you rely on a transaction.
- **Checked window** opens, shows its named controls, closes and opens again at level 10 with Blizzard's code. Its artwork, its place and the answers of a live server have no proof.
- **Dialog model** covers the simulated dialog surface and the named checks. Button text alone cannot prove that a click is safe or that a server accepts it.
- **Supplied host** uses a frame from a test. **Partial** identifies a specific limit. **Unknown** needs evidence. None earns interaction credit.
- **Off track** means the source falls outside the selected load path. **Unavailable** and **Restricted** require evidence of absence or a restriction. An unused name alone proves neither.

Use a [rendered check](visual-setup.md#verify-rendered-plan-cards) for clipping or click targets. Keep native art, protected input and server outcomes in the in-game plan.

## Read the checklist

**Lookup** selects an author-supplied record. The test can establish selection, bounds and arity while the meaning and order of the fields remain open. **State** tests an explicit flag, count or local transition. **Request** captures intent only. **Subscription** exercises a fallback when registration is unavailable. **Widget** tests a named, optional effect. Each of those five paths is inferred. **Excluded** records the approved boundary.

Use the [fixture guide](fixtures.md#conditional-compatibility-fixtures) to reproduce a row. The [source and observation notes](contracts.md#conditional-addon-contracts) identify which parts have independent evidence. The final column describes how to improve the model if the workflow matters. It is not a list of mandatory player tasks.

### Events

| Client | API or event | Scope | Path | Tested behavior or boundary | Evidence to improve it |
|---|---|---|---|---|---|
| Era | `ACCOUNT_MONEY` | Deferred | Subscription | Exercise the unavailable account listener alongside PLAYER_MONEY. | Compare registration and account storage changes on an eligible Era client. |
| Era | `HONOR_LEVEL_UPDATE` | Deferred | Subscription | Keep the rank and kill listeners usable when this listener fails. | Check registration separately from a real honor change. |
| Era | `SUPER_TRACKING_CHANGED` | Deferred | Subscription | Exercise the quest watch fallback without a super tracking subscription. | Check event validity and a real tracking change on this build. |
| Forever | `PLAYERBANKBAGSLOTS_CHANGED` | Required | Subscription | Refuse the legacy listener. Test BANK_TABS_CHANGED on the bank path. | Separate a thrown error from refusal. Compare tab and slot changes. |

### Character and group queries

| Client | API or event | Scope | Path | Tested behavior or boundary | Evidence to improve it |
|---|---|---|---|---|---|
| Era | `GetBattlegroundPoints` | Required | State | Read two supplied team totals and the cap for a completed match. | Compare both direct reads with independent visible totals at match end. |
| Era | `GetAchievementReward` | Deferred | Lookup | Select a result by achievement ID and reward index. | Record a positive count and the first and last reward tuples. |
| Era | `GetInspectTalent` | Deferred | Lookup | Select a talent by tab and index after inspection of the same GUID. | Confirm argument order and inspect results before and after readiness. |
| Era | `GetLFGRoleUpdateMember` | Deferred | Lookup | Read one indexed member of the current role check. | Compare member order and fields during a role check and after it ends. |
| Era | `GetNumScenarios` | Deferred | State | Count the supplied scenario choices without enabling the finder. | Compare the native total with the available choices on an enabled client. |
| Era | `GetWarGameQueueStatus` | Deferred | Lookup | Read a supplied status independently of a queue request. | Establish arguments and compare idle, pending and accepted results. |
| Era | `GuildMasterAbsent` | Deferred | State | Read an explicit absence flag independent of replacement rights. | Compare absence and replacement rights in two known guild states. |
| Era | `GetArenaTeamGdfInfo` | Deferred | Lookup | Select a supplied record by team index in a team season. | Verify index versus team ID and the returned fields. |
| Forever | `GetBattlegroundPoints` | Deferred | State | Read two supplied team totals and the cap for a completed match. | Compare both direct reads with independent visible totals at match end. |
| Forever | `GetAchievementReward` | Deferred | Lookup | Select a result by achievement ID and reward index. | Record a positive count and the first and last reward tuples. |
| Forever | `GetInspectTalent` | Deferred | Lookup | Select a talent by tab and index after inspection of the same GUID. | Confirm argument order and inspect results before and after readiness. |
| Forever | `GetLFGRoleUpdateMember` | Deferred | Lookup | Read one indexed member of the current role check. | Compare member order and fields during a role check and after it ends. |
| Forever | `GetNumScenarios` | Deferred | State | Count the supplied scenario choices without enabling the finder. | Compare the native total with the available choices on an enabled client. |
| Forever | `GetWarGameQueueStatus` | Deferred | Lookup | Read a supplied status independently of a queue request. | Establish arguments and compare idle, pending and accepted results. |
| Forever | `GuildMasterAbsent` | Deferred | State | Read an explicit absence flag independent of replacement rights. | Compare absence and replacement rights in two known guild states. |
| Forever | `GetPvpTalentInfoBySpecialization` | Deferred | Lookup | Resolve an explicit specialization and index to the existing talent ID provider. | Compare the actual arguments and tuple with a known selected talent. |

### Loot, trade and quests

| Client | API or event | Scope | Path | Tested behavior or boundary | Evidence to improve it |
|---|---|---|---|---|---|
| Era | `C_LootHistory.GetExpiration` | Deferred | State | Read an opaque nonnegative setting without aging rolls. | Measure idle and configured values and identify units. |
| Era | `C_LootHistory.SetExpiration` | Deferred | State | Round-trip one opaque number without removing any rolls. | Confirm accepted bounds, persistence and expiry effects. |
| Era | `SetLootPortrait` | Deferred | State | Apply a supplied texture to an existing portrait during open loot. | Compare the real target and selected texture for two loot sources. |
| Era | `StartAuction` | Deferred | Request | Record five historical arguments for an eligible sell slot. No sale or charge. | Check a supported caller and native denial or acceptance before modeling effects. |
| Forever | `SetLootPortrait` | Deferred | State | Apply a supplied texture to an existing portrait during open loot. | Compare the real target and selected texture for two loot sources. |
| Forever | `ArchaeologyGetIconInfo` | Deferred | Lookup | Select one indexed icon tuple in the current research snapshot. | Confirm what the index selects and record its field order. |
| Forever | `GetNumTreasurePickerItems` | Deferred | State | Count the explicit picker rows independently of ordinary quest rewards. | Compare empty and populated picker counts. |
| Forever | `GetTreasurePickerItemInfo` | Deferred | Lookup | Read the selected item tuple for the matching picker quest. | Confirm the optional quest ID and capture two distinct item results. |
| Forever | `GetTaskPOIs` | Deferred | State | Write eligible task IDs in supplied order to the caller’s table. | Compare table identity, old contents, order and the no-table return. |
| Forever | `GetPlayerTradeCurrency` | Deferred | Lookup | Read the player side of an open trade from its own supplied tuple. | Compare zero and nonzero offers with the other side held constant. |
| Forever | `GetTargetTradeCurrency` | Deferred | Lookup | Read the target side of an open trade from its own supplied tuple. | Compare zero and nonzero offers with the other side held constant. |

### Special-purpose APIs

| Client | API or event | Scope | Path | Tested behavior or boundary | Evidence to improve it |
|---|---|---|---|---|---|
| Era | `C_ArrowCalloutManager.HideCallout` | Deferred | State | Remove only the requested ID from the local visible set. | Confirm the key, notification, and whether acknowledgement is separate. |
| Era | `C_Debug.DashboardIsEnabled` | Deferred | State | Read an explicit dashboard flag without operating debug tools. | Confirm whether an ordinary addon gets a boolean or a denial. |
| Forever | `C_ArrowCalloutManager.HideCallout` | Deferred | State | Remove only the requested ID from the local visible set. | Confirm the key, notification, and whether acknowledgement is separate. |
| Forever | `C_Debug.DashboardIsEnabled` | Deferred | State | Read an explicit dashboard flag without operating debug tools. | Confirm whether an ordinary addon gets a boolean or a denial. |
| Forever | `C_Trophy.MonumentCloseMonumentUI` | Deferred | State | Close an explicitly open panel once and deliver the zero-argument callback. | Verify panel availability, callback cause and order on this client. |
| Forever | `C_WoWLabsMatchmaking.IsWowLabsMatchmakingMember` | Deferred | State | Read an explicit membership flag without joining a service. | Confirm member and nonmember results in a supported mode. |
| Forever | `Kiosk.ShouldDeleteAllCharacters` | Deferred | State | Read the policy only in an enabled simulated session. No deletion. | Verify the read permission and return type from an authorized source. |

### Widget effects

| Client | API or event | Scope | Path | Tested behavior or boundary | Evidence to improve it |
|---|---|---|---|---|---|
| Era | `widgetMethods.AdvanceTime` | Deferred | Widget | Advance a named preview by a supplied interval without changing the game clock. | Measure per-call animation progress and callbacks for a known model. |
| Era | `widgetMethods.ResetInputMode` | Deferred | Widget | Assume a focused edit box ends composition and retains focus. | Compare composition, cursor and focus with and without reset. |
| Era | `widgetMethods.TakeActor` | Deferred | Widget | Remove the specified actor index once from the local list. | Compare actor identities, order, count and ownership across the call. |
| Era | `widgetMethods.ZeroCachedCenterXY` | Deferred | Widget | Zero two supplied preview coordinates without changing transform mode. | Check the visible pivot before and after a model reset and rotation. |
| Forever | `widgetMethods.AdvanceTime` | Deferred | Widget | Advance a named preview by a supplied interval without changing the game clock. | Measure per-call animation progress and callbacks for a known model. |
| Forever | `widgetMethods.ResetInputMode` | Deferred | Widget | Assume a focused edit box ends composition and retains focus. | Compare composition, cursor and focus with and without reset. |
| Forever | `widgetMethods.TakeActor` | Deferred | Widget | Remove the specified actor index once from the local list. | Compare actor identities, order, count and ownership across the call. |
| Forever | `widgetMethods.ZeroCachedCenterXY` | Deferred | Widget | Zero two supplied preview coordinates without changing transform mode. | Check the visible pivot before and after a model reset and rotation. |

### Excluded operations

| Client | API or event | Scope | Path | Tested behavior or boundary | Evidence to improve it |
|---|---|---|---|---|---|
| Era | `C_Debug.ToggleDebugCharInfo` | Excluded | Excluded | Detect calls. Do not operate the internal character debug display. | Reopen for an approved addon dependency or changed access on this build. |
| Era | `C_Debug.ToggleWindDebugMenu` | Excluded | Excluded | Detect calls. Do not operate the internal wind debug menu. | Reopen for an approved addon dependency or changed access on this build. |
| Era | `Kiosk.ShutdownSession` | Excluded | Excluded | Detect calls. Do not operate the kiosk shutdown. | Reopen for an approved addon dependency or changed access on this build. |
| Forever | `C_Debug.ToggleDebugCharInfo` | Excluded | Excluded | Detect calls. Do not operate the internal character debug display. | Reopen for an approved addon dependency or changed access on this build. |
| Forever | `Kiosk.ShutdownSession` | Excluded | Excluded | Detect calls. Do not operate the kiosk shutdown. | Reopen for an approved addon dependency or changed access on this build. |

## Keep the evidence honest

In the source checkout, `tools/gap-scope.json` controls priorities. The [model scopes](../tools/model-scopes.json) identify the actual providers. A new build needs a fresh review. The checklist test in `tools/test_ui_source.py` checks both sources against this document. The addon test in `tools/test_ct.py` calls each in-scope dependency from addon code, checks the confidence labels and requires a diagnostic trace. The trace tests in `tools/test_trace_gaps.py` reject refused registrations and injected deliveries as evidence of a native trigger.

For a new observation, record the build, setup, inputs, return count, nil positions, event sequence and a control. Add an anonymized regression and change one edge to prove it can fail. Update this table, the scope files and the [tracking issue](https://github.com/NullStatBonus/wow-checkthat/issues/974) together. Keep a partial designation for unverified contexts. Use a guided in-game check only when a real observation would change the decision.
