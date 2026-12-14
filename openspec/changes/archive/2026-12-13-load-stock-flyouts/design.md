## Context

GamepadFlyoutMixin copies FlyoutPopupMixin and GamepadSpellFlyoutMixin copies GamepadFlyoutMixin.

## Goals / Non-Goals

Restore both inheritance paths. Keep existing packaged controls and input behavior.

## Decisions

Include Blizzard_Flyout once in the late addon list before gamepad code. Its TOC loads Flyout.lua after shared XML base. No method copies are needed in the harness.

## Risks / Trade-offs

Stock popup definitions also affect template buttons. Exercise placement, selection and close behavior on both clients.
