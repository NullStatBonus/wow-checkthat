# Shared player UI

## Context

CheckThat has two consumers. The addon runs the checklist in WoW. The developer toolkit runs addon tests without a game installation. Only the player addon will embed LibThatThat (LTT).

The baseline is the published `CheckThat-v1.5.0.zip`, SHA-256 `cd12549fc80e30a348ef8ce18e6407926c7b99462f844ddee53be22b01e5babd`. After normalizing line endings, the player code changes already in 1.6.0 were confined to the two TOCs, Card and Plan. LibDeflate differs in release substitutions. See [surface inventory](inventory.md) for call sites and ownership.

## Goals / Non-Goals

Retain the existing command routes, the meaning of old checks, the runner's ownership of actions and every player's stored results. Keep this change in 1.6.0. No new preferences for palettes, profile manager, gameplay automation or tutorial. Keep reference addons, sample data and the HTML review out of the shipped addon. The independent harness must remain usable with no LTT files present.

Library work stays upstream. Track independent [surface opacity](https://github.com/NullStatBonus/wow-libthatthat/issues/74), [registered Ace groups](https://github.com/NullStatBonus/wow-libthatthat/issues/77), [a second tracker action](https://github.com/NullStatBonus/wow-libthatthat/issues/83) and [warm refresh cost](https://github.com/NullStatBonus/wow-libthatthat/issues/85). The owner requested lighter secondary actions after playing on Forever. The owner approved the steel header and verdict accents in the interactive follow-up. Use the shared 24 × 22 previous and next buttons and scale a square command to 22 × 22 for collapse. The standard Blizzard Close icon also used by LTT stays in place pending [LTT #88](https://github.com/NullStatBonus/wow-libthatthat/issues/88). Keep native text buttons for Menu, Categories, Add note and the tracker filter pending [LTT #86](https://github.com/NullStatBonus/wow-libthatthat/issues/86). Disarm the mouse-only tracker and guard menu reuse pending [LTT #87](https://github.com/NullStatBonus/wow-libthatthat/issues/87). Keep primary commands on the shared provider.

## Decisions

- Use the [pinned contract](https://github.com/NullStatBonus/wow-libthatthat/blob/617f688f80f56a14695883863dc699a361852948/docs/UX-CONTRACT.md), [action states](https://github.com/NullStatBonus/wow-libthatthat/blob/617f688f80f56a14695883863dc699a361852948/docs/BUTTONS.md) and CheckThat's existing card, tracker and Home workflows. Put the player's question first. Keep scope, the reason for a block and the next safe action visible. Use a dark surface, warm headings, compact rows with eight units of spacing, a persistent selection marker and ice-blue keyboard focus. Reduce the sidebar to a selector before narrowing controls. Let long details scroll while important actions stay reachable. No bright permanent panels or duplicate button borders.
- Review a working `build/checkthat-817/index.html` with synthetic records before changing player presentation. Keep test fixtures separate from the UI. Check keyboard, return paths, errors, recovery, compact and wide layouts. The owner approved the interactive preview for PR #1036 after the 340, 580 and 940 pixel browser checks. The preview uses synthetic data. Its scenario controls stay outside the addon.
- Use the verified minor 16 source with minor 14 capability checks for existing APIs, existing Ace modules and a single LibStub. Resolve the active method when used. Avoid assigning a packaged identity to an unverified active library. Verify the archive against staging. The toolkit includes the complete player addon for TOC tests. Its standalone CLI runs independently of LTT.
- Mount [NewProfilesPage](https://github.com/NullStatBonus/wow-libthatthat/blob/617f688f80f56a14695883863dc699a361852948/docs/PROFILES.md) unchanged after Advanced. The owner approved the CheckThat six-row preview in `build/checkthat-817/profiles16.html`. The host supplies raw profile data and one operation per accepted request. LTT owns confirmation and cleanup. Keep the registered Ace tree for the other supported pages. An unavailable provider cannot open an alternate Profiles page.
- Register the Profiles launcher as a Blizzard canvas under the existing root. Wait for the current visibility callbacks to finish before opening a window, and ignore a launcher that has since closed. The Ace launcher otherwise opens its own pane before CheckThat can redirect it.
- Use Blizzard’s late-loaded linear view factory when available. Its resize callback needs layout and acquisition state. The packaged view inherits its layout query from the existing mixin.
- Keep secure Run and its parent under the addon's control. Use scoped controls for ordinary actions. Retain draft, selection, filter, focus and scroll on return from overlays. A secondary tracker action does not select or run a step.
- Keep import editable and reports read-only. Preserve original evidence text, numeric timestamps and earlier checks when formatting diagnostics. Test prior compiled plans unchanged. Treat presentation time and observation time separately.
- Resolve nested anchors in the simulator, independent of capture. In rendered views honor wrapping at fractional line heights. Keep clipping errors observable.

## Risks / Trade-offs

A later provider can replace an embedded implementation. A hidden or stale callback could commit a result. Check both load orders, incomplete providers, stale prompts, combat and interruption. Compare saved values before and after navigation and rollback. Keep results for offline tests, browser simulation and player checks separate. Native focus, copy, protected input and stacking require evidence on both clients before closing #817.
