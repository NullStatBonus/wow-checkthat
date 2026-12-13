## ADDED Requirements

### Requirement: Shared UI helpers preserve frame state

Level 9 SHALL use current frame state for supported chat, compact unit, merchant, scroll and panel helpers on both clients.

#### Scenario: Copy docked chat settings

- **WHEN** settings are copied to a locked docked frame
- **THEN** the frame keeps its docked lock state

#### Scenario: Scroll to an oversized entry

- **WHEN** a row is taller than its scroll frame
- **THEN** scrolling to the row keeps its top visible at the selected scroll step

#### Scenario: Replace the widget layout handler

- **WHEN** a Forever player choice lays out its option widgets after the public handler changes
- **THEN** the replacement receives the layout calls with and without local UI source

### Requirement: Untagged empty callbacks receive no implementation credit

The inventory probe SHALL apply the empty-body rule to untagged harness functions after identifying generated stubs and recordings.

#### Scenario: A dialog has an empty cancel handler

- **WHEN** an untagged dialog performs an action on accept and does nothing on cancel
- **THEN** the accept callback is modeled and the cancel callback is defaulted
