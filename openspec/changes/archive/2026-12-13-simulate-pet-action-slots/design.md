## Context

The stock pet bar dispatches slot indices. Regular action bars can refer to those slots through a different index. The existing player cast helper has a sequence and event lifecycle.

## Goals / Non-Goals

Exercise offline slot changes, cooldowns and target identity. Protected input, live combat effects and exact network timing remain outside this model.

## Decisions

Reuse mode and movement providers. Preserve the pet target when the player switches focus. Anchor remaining cooldowns when the fixture is applied. Use a shared cast helper with separate caster records. Use a harvested spell for the assisted rotation test so it can load without source.

## Risks / Trade-offs

These transitions use scenario data. Timed cast outcomes require explicit evidence through castResult. The simulator cannot predict server acceptance.
