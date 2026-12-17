## Context

The client XML export drops inline handlers. Global frames can also copy stubs before the Lua models load.

## Goals / Non-Goals

Preserve client callback order and visible state. Pixel layout and colorblind glyphs require visual evidence (#496). Formatting messages does not simulate auction transactions.

## Decisions

Use current localized strings and census availability. Fill in the omitted inline cleanup, retain explicit supplied scripts and refresh only copied stubs on existing tooltip objects. Keep Era detachment separate from shared frame hiding.

## Risks / Trade-offs

Line height is an estimate. Verify both clients with and without local UI source. Check pre-existing callbacks and repeated tooltip use with independent fixtures.
