## Context
M6, M7 and M8 contain fixed inputs in the probe and recorded outputs for both builds.

## Goals
Catch differences in arity, error handling and display text under #494.

## Decisions
Run the original readers with synthetic inputs in the harness. Keep the replay local. Compare captured rows, including false and nil results. Use a returning handler for protected calls. Normalize only locations and local names in Era Lua math errors.

## Risks
The captures omit money and some name contexts. The checks cover the retained observations.

## Non-Goals
No general claim about all locales or all possible arguments.
