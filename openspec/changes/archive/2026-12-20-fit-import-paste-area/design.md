## Context

The shared window reports its usable height after it places the title and status. The old import code measured only the width and left the paste control at its default height.

## Goals / Non-Goals

Use the available space and keep Import and Cancel reachable. Leave plan selection, validation, submission, focus and copy windows unchanged.

## Decisions

Measure the selector at the current width and reserve its height plus the existing 12-unit gap. Pass the nonnegative remainder to the multiline control. Return the actual combined height so the outer window can scroll when space is tight. LibThatThat owns its action area and text scrolling.

## Risks / Trade-offs

LibStub retains the first copy at an equal minor. An earlier private minor 17 ignores the third refresh argument and keeps its smaller editor. It can still select, paste, cancel and import plans. No global overrides or extra controls are needed.
