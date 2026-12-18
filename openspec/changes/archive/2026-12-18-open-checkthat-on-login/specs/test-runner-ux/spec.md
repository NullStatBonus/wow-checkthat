## ADDED Requirements

### Requirement: Checklist visibility at login

At login or UI reload, CheckThat SHALL base checklist resumption on the current character's unresolved steps. A saved run with all selected steps resolved SHALL remain available for review without automatically showing the card or announcing a resume.

#### Scenario: Unfinished checklist

- **WHEN** the current character reloads with a pending foreground step
- **THEN** the checklist opens and the resume message refers to the same run

#### Scenario: Completed checklist without an explicit end

- **WHEN** all selected steps have Pass, Partial, Fail or Skip results and the player reloads without ending the run
- **THEN** the checklist stays closed, no resume message appears and the recorded results remain available

#### Scenario: No current work

- **WHEN** the player logs in without a current run or reloads after ending it
- **THEN** CheckThat neither opens the checklist nor announces a resume
