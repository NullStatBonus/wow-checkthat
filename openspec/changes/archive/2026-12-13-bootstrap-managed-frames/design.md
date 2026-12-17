## Context

The Forever census contains the manager and tutorial frame identities. Their TOCs define the manager before the dependent tutorial. Stock code reads C_FrameManager during registration.

## Goals / Non-Goals

Reuse the stock event lifecycle and managed frame behavior. Leave the tutorial campaign and unrelated frames alone.

## Decisions

Apply the selected nonvirtual XML roots to the captured frames after provider installation. Keep the managed mixin in the regular source pass because it depends on frame mixins instead of tutorial classes. Store per-type state on the simulated client.

## Risks / Trade-offs

Visibility starts false until the scenario supplies an update. Tests cover event ordering, duplicate registration, tutorial layout and full refresh. Rendering still needs in-game review.
