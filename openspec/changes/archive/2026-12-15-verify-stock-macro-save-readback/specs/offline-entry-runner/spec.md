## ADDED Requirements

### Requirement: Macro fixture edit readback
Level 9 SHALL apply a valid edit to the selected macro fixture before notifying listeners, preserving omitted fields and the separate account and character ranges.

#### Scenario: Stock editor saves a changed body twice
- **WHEN** the Era stock editor saves a changed body and immediately saves again without another change
- **THEN** the probe observes exactly one edit and reads the changed body by slot and name

#### Scenario: Invalid or combat edit
- **WHEN** an edit targets an absent slot, supplies an invalid field type or occurs in combat
- **THEN** the supplied macros remain unchanged and no update event fires
