## ADDED Requirements

### Requirement: Removing a plan in Settings
Remove plan on the Plans page SHALL remove the loaded plan and keep its runs, their results and the recent list. It SHALL clear a Start screen or import shown for that plan, redraw the card at once and log `plan removed <addon>`.

#### Scenario: Start screen of the removed plan
- **WHEN** the card shows a plan's Start screen and the player removes that plan in Settings
- **THEN** the card no longer shows that Start screen and the debug log has `plan removed <addon>`
