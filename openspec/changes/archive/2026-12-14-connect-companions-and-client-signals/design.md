## Context

Both clients expose companion, finder and settings calls. Forever has additional input, cooldown and tutorial services.

## Goals

Let addons query the new state inside callbacks and keep client-specific behavior separate.

## Decisions

Use explicit journal identifiers. Keep curve data limited to known samples and use the fixture clock for duration queries. Preserve the legacy season reward shape.

## Risks

No live measurement establishes account event payloads or native delivery timing. Explicit fixtures control availability and outcomes.

## Non-Goals

Live event calibration (#545), account export and tutorial travel (#547).
