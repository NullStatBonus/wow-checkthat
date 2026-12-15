## Why
Primitive-only auditing missed malformed GUIDs, numerically backed enumerations and structure fields. The probe also reported secret proxies as ordinary tables.

## What Changes
Keep referenced field declarations in the event manifests. Match them to client data. Surface required GUIDs received as nil for review.

## Impact
The callback report adds diagnostics without storing argument values or changing addon results.
