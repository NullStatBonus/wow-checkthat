## Context

The Era 71313 observation had two ordinary choices. The first result held a name, texture, quantity, quality and usability flag. The Forever 71427 observation had zero choices and no signature.

## Goals / Non-Goals

Remove false item ID availability from the Era choice getter. Preserve missing items, other item kinds and the log getter. Do not infer a picker result, usability formula or Forever observation (#989, #991).

## Decisions

Apply the five-result shape to populated Era choices, using the first observed choice as evidence. Read the same fixture fields as before. Count nil positions explicitly. Exercise a six-result mutation and the cross-client boundary.

## Risks / Trade-offs

Reading five local variables would mask a sixth value. Test both result count and values. A matching shape establishes no equality of payloads.
