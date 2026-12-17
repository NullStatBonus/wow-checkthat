## Context
The listener covers the full manifest in one runner invocation per client.
## Goals
Reuse existing providers and preserve every previously observed trigger.
## Decisions
Drive the fake APIs for mail, binding, barber, auction, social, voice, quest, group, PvP and pet workflows. Use separate incoming triggers for supplied notices. Exclude gated Club Finder, guild achievement and challenge paths.
## Risks
State changes can trigger adjacent callbacks. Compare the previous trigger sets and verify payload counts and types against the pinned manifests.
## Non-Goals
Remaining unobserved entries stay in #877. Live parity belongs to #494.
