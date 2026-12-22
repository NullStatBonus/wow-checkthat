## Context

The browser handoff applies to ec13fa26. Use the existing level 9 harness, review bindings and Playwright viewer. The reviewed implementation plan is on #1019, comment 7868865579.

## Goals / Non-Goals

Require real browser observations, preserve old imports and isolate client artifacts. No automated game input or browser credit for native verdicts. Revision comparison follows separately in #1030.

Matching every native glyph or tab texture is outside this delivery. Track exact Forever text metrics and tab art in #1031. The 71542 refresh in #1032 matches the UI source and census while keeping older evidence separate. Mark approximations in reports.

## Decisions

ct:1 unchanged through needs 5. ct:2 requires minimum reader needs 6 (source may omit, compiler sets; wire mandatory). Each expanded step requires visual, either exactly {exclude:'nonvisual'|'native-only'} OR {target:ID, at:'before'|'after', subject?:'self'|'uniqueTextChild', checks:[{id:ID,kind:'text',equals:nonempty <=256 UTF8 bytes} or {id:ID,kind:'centered',withinPixels:integer 0..32} or {id:ID,kind:'fits'|'painted'|'receivesPointer'}], input?:{id:ID,kind:'click',at:'center',callbacks:1}}. 1..16 checks. ID ASCII [A-Za-z][A-Za-z0-9_-]{0,63}. Unique check/input ids within card. Strict shapes. input only before with self and receivesPointer. No new executable behavior.

One scenario binds target aliases at card checkpoints. Match actual browser observations once by exact reviewed plan, client, scenario and card. Require a fresh hit on the same item before dispatch. A required missing check blocks success. Keep implicit flow rehearsal separate. Preserve the !CT1! transport and results format.

For #1033, rank captured frame owners with the simulator’s mouse focus comparator. Store the rank on the frame and its regions, preserving IDs. Apply region layer and sublevel inside the owner. Resolve anchored scroll children before applying the viewport offset. Explicit strata and levels still win.

Use the harness TOC reader for each selected client to include declared sibling dependencies and nested XML in the source digest. Bind every plan before flow replay. Record on-demand siblings before their first compilation. Check the same inputs after the last control and resolve requested media again with a fresh cache. Keep local paths out of the media digest report. Observe simulated button clicks and hook dispatches as well as test helper clicks.

Each client reconciles rendered proof with its applicable compiled cards. Missing or repeated results block success. Text checks require an unclipped match. A separate paint check can detect visible pixels even on a partly clipped label.

Forever 71542 uses 182 widths of three-character samples to estimate Friz text in Lua. These are held out only from the browser calibration. The stock tab inherits the small font declared by the pinned XML unless the addon overrides it. When all six stock background pieces overlap on the observed build, use the two native screenshots to break ties between side textures. Preserve explicit draw layers and sublevels. Scene capture reads stored font attributes without running addon getters.

Era 71313 uses the stock Classic XML for the tab sides and the stock resize function for its label. Both installations have identical Friz files. The same inferred font rule keeps the two Era browser widths within two physical pixels. The Era center strips are inferred only for the viewer. The native recordings remain unchanged.

The source-only calibration tool reads a saved fixture without running Lua from that file. It isolates both panel images at native resolution and keeps the report private. Browser hit checks use recorded positions. The same inputs must replay through the harness with the same receiver sequence. Human review of the two images remains independent.

## Risks / Trade-offs

Fonts, assets and stacking can differ from the game. Qualify synthetic observations separately. Check sensitive native evidence locally on each client before release. Reject stale artifacts and partial approval.
