## Decisions

Check the real metatable before the attempted call because a protected metatable can mask a callable or impersonate one. Check raw keys before indexing because a lookup can initialize a missing setting. Continue using normal lookups for the legacy test outcome. Route rejected labels through the existing conflict filter. Keep simulator confidence independent from scenario status.

## Non-Goals

No semantic inference about arbitrary callback bodies or effective settings. Existing tests without required checks retain their behavior.
