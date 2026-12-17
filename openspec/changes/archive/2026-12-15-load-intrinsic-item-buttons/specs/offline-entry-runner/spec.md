## ADDED Requirements

### Requirement: Use client-specific item button definitions
Level 9 SHALL build intrinsic item buttons from the matching client XML and respect measured template availability.

#### Scenario: Create an intrinsic item button
- **WHEN** an addon creates an ItemButton
- **THEN** the regions follow the pinned order and layers, with a mask only on Forever

#### Scenario: Request a Classic virtual template on Forever
- **WHEN** addon code requests ItemButtonTemplate on Forever and no addon defines it
- **THEN** CreateFrame raises the recorded missing inherited node error
