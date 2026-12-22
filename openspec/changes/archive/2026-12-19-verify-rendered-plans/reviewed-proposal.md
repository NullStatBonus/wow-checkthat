# CheckThat 1.6.0 — Test what an addon draws

Reviewed proposal for [#1019](https://github.com/NullStatBonus/wow-checkthat/issues/1019) · Classic Era and Forever

**Release test.** Change only the displayed UI. A test that still passes its Lua assertions must catch the clipped text, covered control or incorrect highlight and identify the failing card. Repair the fault and the same scenario must pass on both clients.

## What an author writes

The proposed command is `ct check-plan ADDON plans/foundation.yaml --visual`. Reuse the actual addon test, its scenario and the exact compiled plan. The existing foundation example already maps its `display` card to the `text` assertion in the `foundation` scenario. Add portable intent to that card. The YAML below is a step excerpt using proposed field names. Declare `ct: 2` at the root.

```yaml
id: display
# Keep the existing action, call, expect and verify fields.
visual:
  at: after
  target: banner
  subject: uniqueTextChild
  checks:
    - { id: message, kind: text, equals: "Sample alert" }
    - { id: whole, kind: fits }
    - { id: place, kind: centered, withinPixels: 1 }
    - { id: paint, kind: painted }
```

Trusted test Lua binds the current addon frame at the named observation. It owns setup, events, virtual time and behavioral assertions. Here the subject is the unique text region under the bound banner. Resolve the child by identity before comparing its text. A missing or ambiguous child cannot pass. A stock widget is eligible only through an explicitly reviewed binding.

```lua
ctx.eq(ctx.entry("display"), "Sample alert", "text")
if ctx.capture then
    ctx.capture("display", { banner = ctx.ns.banner })
end
```

The adapter maps card → observed scenario assertion → checkpoint → bound frame → browser check. It consumes the existing review file and scenario manifest. It compiles a small fixed list of checks for the shared Playwright executor. No JavaScript rewrite or parsing of player instructions. Standalone addon tests can use the same executor without a plan. A compiled string carries the requirements. Running them still requires the trusted addon, tests, bindings and local assets.

For a card that needs a click, the proposed input field is `visual.input: { id: select, kind: click, at: center, callbacks: 1 }` with a bound button and a before-action checkpoint. The trusted hook yields through the prototype's existing pause mechanism. A visual verification session must either consume the declared input or fail. The ordinary scenario can still use its Lua interaction without a browser. No player input is automated.

The card report should distinguish a passing Lua text check, a failed rendered check with actual clipped bounds and a private diagnostic crop, and a pending player observation. The browser cannot mark a player check complete.

## Format and compatibility

- Add a sibling v2 schema. Keep the original schema, accepted v1 plans and exact compiler output for valid v1 sources. New tools and addon read both majors. Old addons can still receive v1 plans. V2 requires the new reader. Preserve declared major through compilation and storage, with proposed minimum reader revision 6 for v2 and existing v1 rules. Never infer a downgrade. Keep the `!CT1!` envelope and results major 1.
- Use exact numeric version dispatch before normalization. Reject ambiguous input, duplicate keys, unsupported versions and invalid v2 shapes without altering stored state. Use bounded enums, IDs, expected values and tolerances. Reject unknown instruction fields, invalid numbers, empty check lists and excessive payloads. Validate case expansion and client restrictions. Keep existing import size limits. V2 contains no executable behavior, browser selectors, URLs or paths. The addon validates and stores the metadata. It runs only the ordinary plan logic.
- Every applicable expanded v2 card declares checks or a limited reviewed exclusion such as a nonvisual read or a native-only judgment. List exclusions separately. Require a nonempty rendered set for each requested client, a reviewed inventory bound to the plan and explicit review of any removed obligation or changed exemption. No browser obligation on legacy imports. Require an explicit v2 authoring step to add portable assertions.
- Compare full compiled content and a reviewed inventory bound to that content. Include loaded addon code and XML, local changes, transitive dependencies, assets, test source, review, client, pins, environment and executor in offline evidence identity. This provenance invalidates old evidence when the implementation changes. Keep stable reference keys independent of addon commit so regressions are still compared. Preserve existing plan-store disambiguation and the exact v1 plan used by an unfinished run. Do not rely solely on a short checksum or reuse results by card name. Round-trip v1 and v2 through Python, Lua, saved data, reload and supported exports, including absent and empty optional fields. No player migration.

## How to earn a pass

1. Resolve the exact import and independently expected client, scenario, expanded card, occurrence, phase, target and check/action IDs before launch. Reuse `plan_check.verify_behavior` and the actual `ct.addon_tests` path. Flow rehearsal can simulate facts and Pass. Never credit it as addon or visual proof. Each required observation is consumed once. Preserve async evidence at its occurrence even if focus changes. Require explicit sequencing for repeated actions.
2. Bind aliases to the intended live addon or declared stock widget in the current UI tree. Validate ownership, visible ancestry, unique item and current generation. Never search a page for any matching string. Freeze virtual time at the checkpoint, settle fonts, images and layout without ticking the game. Stability across time needs another explicit observation.
3. Check actual rendered text, clipping, scroll viewport and measured bounds. Test paint separately from mouse eligibility. For a scoped paint check compare a stable crop with only the intended label or region suppressed without reflow. Changing the parent background proves nothing about its child. A changed crop establishes contribution only. Require an independent expected mask or calibrated reference for complete visibility where occlusion is possible. A fully covered label must fail even if clicks pass through. Treat partial or ambiguous evidence as incomplete for full-visibility claims. Use a reviewed synthetic two-row marker to detect missing, duplicated and swapped highlights. Private image references remain optional.
4. For an input card, drive an actual browser pointer. Check the browser hit and fresh Lua hit at the same transformed event point using independent paths. Revalidate binding, generation and geometry just before dispatch. Browser action replaces direct input in that test. No fallback or forced click. Require the declared count of correlated callbacks and observed effect, then check the painted result again after refresh and reload. A stale target dispatches nothing. An already-correct end state alone earns no action credit.
5. Write fresh bounded artifacts and publish a completion marker only after all expected evidence reconciles. Explicit visual checks return 0 for a complete pass, 1 for regression, 2 for invalid input or infrastructure failure, 3 for insufficient evidence. Preserve causes, with 2 then 1 then 3 taking precedence. CLI, JSON and JUnit all block on missing required checks. Record pending native observations separately. No visual credit when the option is absent. Normal runs keep their existing meaning and dependencies.

## Release boundaries

Use the pilot as a starting point. Keep the default runner free of browser, game asset and server dependencies. Keep the real Lua harness as the sole simulator and reuse verified Blizzard source. Require calibration before extending confidence beyond the measured scope. Compare both client builds at matched locale, viewport and UI scale. Include alpha, hit insets, strata, clip, text, tabs and atlas differences across installed and extracted art. Uncalibrated dependencies block affected checks. Triage existing evidence first and gather remaining native checks together.

Opt-in interaction and private approval have independent gates. Restrict any interactive endpoint to authenticated loopback, strict origin, typed bounded messages, expiry and cleanup. Replay actual browser input against a fresh session. Separate explicit approval from read-only comparison. Stage changes privately and publish atomically only after complete validation. Pin rendering conditions and reject unsafe links or path overlap. Keep native assets, identifiers and reports local. Browser results cannot prove native delivery, protected actions or server acceptance.

Use a pinned opt-in browser job with both clients in parallel and a source-versus-toolkit smoke test. CI uses declared synthetic fixtures with redistributable assets. It proves failure detection within that fixture. A claim that depends on unavailable native art must return incomplete even in CI. A separate private run supplies the native calibration evidence. Keep ordinary CI browser-free. Ship one 1.6.0 version change at archive. The addon gains the dual reader, so ordinary G2 applies. Keep schema policy unchanged. Update both TOCs, agent contract, changelog, example and skills together. No change to the in-game addon API or offline level.

## Evidence and review record

The local 46-file handoff applied cleanly to `main` at `ec13fa26` in an isolated Git index. The pilot reported a level 12 button behind a level 21 mouse-enabled host that a direct Lua click missed. All 14 temporary image matches carried incomplete evidence. The pilot could skip incomplete cases with a zero exit.

The released `v1.5.0` harness rejected synthetic major 2 imports with and without `needs: 6` on Era and Forever. It also rejected the compiled v2 row plan on both clients. The 1.6.0 development reader accepted the same file. Both readers preserved the unfinished v1 run.

Six synthetic rendered cards passed across the two clients. The packaged toolkit reported both alert cards incomplete when the game font was missing, with exit 3 and two JUnit failures. Playwright MCP selected row 12 in a private preview and resumed the Lua test through reload. Matching native evidence and asset checks are still open. See the [calibration fixture](../tests/visual-calibration/README.md).

Astra, Claude Opus and agy Neon independently reviewed the initial design, the adapter, schema compatibility and integrated proposal. All requested changes. The following cases are release tests.

| Reviewer | Failure that must be caught | Decision |
| --- | --- | --- |
| Astra | CSS moved the button but Lua clicked the old center. One capture satisfied two cards. The label disappeared behind an overlay while its banner was visible. | Share the event point, consume observations once and test the exact child paint. Seed missing and duplicate callbacks and a swapped two-row highlight. |
| Claude Opus | The wrong frame satisfied the label check, the original direct click produced the result, or a prior pass survived a code-only regression. | Reject test-created decoys and stale generations. Correlate input and callback. Change only addon XML and require a fresh failing result. Verify old-reader refusal. |
| agy Neon | Every card opted out, a hidden-by-paint button still received clicks, or a synthetic run silently substituted missing native art. | Bind reviewed coverage to the import. Require explicit input yield, paint checks, and separated synthetic and native evidence profiles. |

The reviewers favored a smaller first delivery. Start with the vertical test and fail-closed reporting. Keep live interaction and private approval gated because both belong to #1019. Do not expand them until the core case works. Preserve explicit virtual time instead of adding automatic ticks during observation. Keep schema v1 intact and extend the reader. This supersedes the draft sidecar format change and the proposed G2 exception.

## Work order and decision

GitHub holds the [task checklist and acceptance gates](https://github.com/NullStatBonus/wow-checkthat/issues/1019#issuecomment-7868865579). Begin with [capture parity](https://github.com/NullStatBonus/wow-checkthat/issues/1016) and [proof of required outcomes](https://github.com/NullStatBonus/wow-checkthat/issues/1026). Exercise [browser input](https://github.com/NullStatBonus/wow-checkthat/issues/1018) and [rendered assertions](https://github.com/NullStatBonus/wow-checkthat/issues/1017) against the covered-button example. Develop the [dual schema reader](https://github.com/NullStatBonus/wow-checkthat/issues/1029) in parallel after the evidence contract. Bring them together in the [plan adapter](https://github.com/NullStatBonus/wow-checkthat/issues/1028), then [verify release compatibility](https://github.com/NullStatBonus/wow-checkthat/issues/1027). The [revision comparison skill](https://github.com/NullStatBonus/wow-checkthat/issues/1030) follows #1019 and stays outside 1.6.0.

The proposed first milestone is the two-client author workflow with a clipped alert, a covered button and a wrong highlight. Reserve broader adoption for after those negative controls demonstrate useful failure reports. The earlier evidence items on [the roadmap](https://github.com/NullStatBonus/wow-checkthat/issues/1006) remain separate.
