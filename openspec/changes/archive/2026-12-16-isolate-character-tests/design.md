## Decisions

One manifest selects units, inventory, services and panels in their original order. Direct invocation shares one helper suite. The parallel runner uses independent processes and its existing worker budget. Each worker handles its own assertions and cleanup.

LuaJIT weak keys cannot release a table when the value holds a closure over the key. Store the method cache on its owning client. This preserves stable method identity and allows collection without forcing a full collection after each case.

The refund test now checks purchase data before confirmation and requires a single equipment notification afterward. The CVar test checks how the stock numeric helper passes a zero-result default into tonumber.

The runner and a cached provider can load separate harness instances. In the loot dialog test, the provider decoded recorded JSON while the runner counted its instructions against the addon. Both instances now share the active hook owner. The provider asks that owner to suspend counting during decoding. The same budget applies after decoding.

## Non-Goals

No changes to native refund or CVar behavior. The script limit stays unchanged.
