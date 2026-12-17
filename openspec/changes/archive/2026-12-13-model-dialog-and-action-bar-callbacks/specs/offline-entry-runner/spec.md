## ADDED Requirements

### Requirement: Roster dialogs and action bars use the current fixture state

Level 9 SHALL support roster and item popup callbacks on both clients and Forever gamepad action editing with optional pet and stance offsets.

#### Scenario: Exclude an existing group member

- **WHEN** the same character belongs to the group and the friends list
- **THEN** a search excluding group members omits that name from both sources

#### Scenario: Handle pending invitations in order

- **WHEN** a player declines the first of two confirmation dialogs
- **THEN** the next confirmation appears with its own ID and text

#### Scenario: Limit deferral to the disabled action

- **WHEN** the matching capture reports Club Finder disabled
- **THEN** the guild listing button is deferred and the guild invitation and autocomplete handlers stay in scope

#### Scenario: Reject an invalid slot

- **WHEN** the caller sets the first standard slot to 200 on Forever
- **THEN** standard page three ends at 283 and 284 lies outside the standard range

#### Scenario: Recover a failed move

- **WHEN** the destination rejects a gamepad action
- **THEN** the edit handler restores the previous slot contents
