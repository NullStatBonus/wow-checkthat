## Context

A clipped row passed the viewport assertion on both clients. A named assertion can also pass with an author-supplied answer. Neither result proves that the player sees the intended outcome.

## Goals / Non-Goals

Require the pilot to detect its own faults (#985). Show conditional results separately and add an independent refresh defect (#986). Keep failed traces for review (#987). The native uncertainties in #974 and the separate catalog stay outside this change.

## Decisions

- Reuse the trusted addon runner and mutate only temporary copies of the bundled pilot. Require the correct scenario, label, diagnostic, provider and client. A different failure cannot count.
- Use the existing client, scenario, measurement and plan evidence. The report separates observed execution, checked outcomes and matched live steps. A required result backed by a mock remains conditional.
- Keep the pinned trace opt-in. A failed client can inform triage. Its aggregate trace cannot establish which tests reached which symbols.

## Risks / Trade-offs

A simulation checks text geometry with modeled font metrics. The player still checks rendering. Source edits that invalidate a mutation require review. No player data belongs in diagnostics.
