## Context
Both clients register the catalog and preview frames. MailFrame requests a permanent letter through the client.

## Goals
Use the source handlers and existing character state to test visible transitions.

## Decisions
Connect inbound requests to the captured panels. Load only the panel attribute handlers and field setters for top-up and refund requests. The preview forwards visibility changes to the child scripts. Mail copies require a free bag slot and preserve the original message.

## Risks
Private shop formats are approximate. Live response ordering for letters remains unmeasured.

## Non-Goals
No transactions, external services or native rendering. Remaining inventory work stays in #547.
