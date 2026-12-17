## Decisions

Reuse the delayed merchant purchase and hidden bag update callback. Require two simulator balance events with one injected bag event between them. The initial balance is 150 copper. After the purchase settles, one report must show 50 copper.

## Non-Goals

This order is a deterministic fixture. Live server latency and event order remain unmeasured.
