## Decisions

Use existing locale state and report unsupported text through the default callback. Locale contexts keep independent state. Test supported number rules against ICU samples without introducing runtime dependencies. Restrict the compatibility export to two unimplemented methods after the stock file succeeds. Keep other namespaces isolated.

## Non-Goals

Full Unicode and ICU parity (#640), native aura validation and secrets (#745), protected click execution and unobserved combination labels (#617) remain outside the model.
