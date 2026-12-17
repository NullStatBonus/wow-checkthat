## Decisions

Attribute each use through the existing chosen-default callback before deduplicating warnings. This keeps test setup independent when the addon later uses the same name. Check addon parents only during template application. Use existing client and XML lookups.

## Non-Goals

No claim that known templates have complete rendering or native behavior. No changes to older offline levels or plan formats.
