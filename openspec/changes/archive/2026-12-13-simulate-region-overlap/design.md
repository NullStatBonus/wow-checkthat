## Context

Classic Era and Forever share region geometry and drag capture. Only Forever exposes scripted focus.

## Decisions

Use the existing rectangle calculation and include edge contact as RectangleMixin does. Read the generated layout slot. Restrict focus to the client surface. Limit drag capture to the current client and restore it on errors.

## Non-Goals

Native edge and abort timing checks remain part of #539 and #638. No renderer or automated game input.

## Risks

Native edge semantics and abort timing may differ. Record assumptions in the contracts. Preserve typed action coverage checks under #735.
