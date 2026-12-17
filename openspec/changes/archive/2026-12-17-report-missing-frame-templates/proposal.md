## Why

An addon could create a frame with missing template behavior and still pass a HIGH confidence gate (#943).

## What Changes

Include unknown templates in level 9 confidence and scenario evidence when addon code uses them. Check virtual parents during instantiation.

## Impact

Existing tests still execute. An explicit HIGH gate can now reject an incomplete frame model.
