## ADDED Requirements

### Requirement: Navigation and tracking controls preserve widget state

Level 9 SHALL preserve the XML button label and model supported navigation, key, chat and status controls on both clients.

#### Scenario: Reuse a navigation button

- **WHEN** a button with an XML font string under the text key receives new text
- **THEN** the font string remains attached and shows the new value

#### Scenario: Add two grid controls before the next frame

- **WHEN** two controls invalidate the same grid before layout runs
- **THEN** one deferred update lays out both controls

#### Scenario: Remove the last combat filter

- **WHEN** deletion is requested with one filter left
- **THEN** the filter stays available
