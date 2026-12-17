## Context

Source-backed UI helpers still depend on native APIs and observable frame state. Attaching a hook or accepting arbitrary method calls gave no proof of the underlying effect.

## Goals / Non-Goals

Model settings layout and options, clock-driven notices and aura tooltip styles using both client trees. Remaining surface coverage belongs to #547. Native typography, sound, edit-mode placement, protected rendering and localization remain outside the models (#741, #742).

## Decisions

Use the existing settings panel request, timer queue and frame state. Preserve the older chainable settings fallback below level 9. Keep incomplete control fixtures usable and report their lower confidence. Install raid fallbacks after the source pass. Use exact step transitions per Blizzard_AuraContainerShared. Run the high-use holdout only when source checks are requested.

## Risks / Trade-offs

A complete high-use name inventory can still hide untested inputs. Keep per-method inventories separate, test transitions directly and compare every name to its previous class.
