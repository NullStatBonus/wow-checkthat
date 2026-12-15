## Why
The distributed harness could not load its request-only provider inventory. A report with stale build labels or a guide containing only a digest could also pass validation.

## What Changes
Ship model-scopes.json with every harness. Check source builds, confidence evidence and both player handoffs against the checkout. Isolate packaged tests from developer configuration.

## Impact
Shared bundle list and toolkit validation for CI and release. No addon changes.
