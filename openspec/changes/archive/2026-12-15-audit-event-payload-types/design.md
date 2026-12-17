## Context
The pinned documentation gives ordered types and nilability. Event coverage previously used only arity.

## Goals
Check every observed argument in the ranked callbacks without collecting values or adding a second probe run.

## Decisions
Include optional types in this branch's revision 2 event manifests. Preserve each declared type and suffix nullable fields with a question mark. Compare only known primitive mappings. Report unchecked fields separately from type mismatches and retain the existing delivery denominator.

## Risks
The Lua representation of some native types is unknown. Both mismatched and unchecked fields can occur on the same event.

## Non-Goals
Live GUID representation remains under #875. This audit leaves explicit event injection and addon test results unchanged.
