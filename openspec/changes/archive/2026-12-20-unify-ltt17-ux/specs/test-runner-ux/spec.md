## MODIFIED Requirements

### Requirement: The card shows a progress tracker
The card SHALL show progress and labelled outcome totals using shared controls. Multiple categories SHALL have individually readable outcomes in Categories. Unknown totals SHALL never invent results. The collapsed card SHALL retain its caption.

#### Scenario: Four categories
- **WHEN** a plan has four categories
- **THEN** the card shows a caption and labelled totals for four categories

#### Scenario: Nine categories
- **WHEN** a plan has nine categories
- **THEN** the card shows one bar and the caption

#### Scenario: Collapsed
- **WHEN** the card is collapsed
- **THEN** the strip keeps the caption

### Requirement: A row in the Categories window offers add, go and rerun
The shared tracker SHALL expand with a boxed plus or minus, jump on a title click and expose the applicable Add, Go and Rerun actions through More. Rerun SHALL ask first. Escape SHALL dismiss the topmost surface only.

#### Scenario: Rerun from the window
- **WHEN** the tester chooses Rerun category on a green category and accepts
- **THEN** its steps reopen and the totals and category state update

#### Scenario: No menu
- **WHEN** the game has no menu API and the tester clicks More on a category with results
- **THEN** a list shows every item of that row and none runs yet

#### Scenario: Pick one
- **WHEN** the tester picks an item in the list
- **THEN** that item runs and the list closes

#### Scenario: Esc with the list open
- **WHEN** the tester presses Esc while the list shows
- **THEN** the list closes and the Categories window stays open

### Requirement: Card layout hierarchy
The card SHALL show header controls, resolved progress and totals, a prominent step title, optional Setup disclosure, Do, Expect, automatic checks, evidence warnings, notes and pinned result actions in that order. Listed tasks SHALL have checkboxes. Each command SHALL open a read-only copy view. When allowed, the protected Run button sits beside the first command. A collapsed card SHALL keep the title and progress caption.

#### Scenario: Unverified step
- **WHEN** a Pass has missing required evidence
- **THEN** the card stays on the step, keeps Do and Expect visible, and shows an amber line with the reason and one recovery action

#### Scenario: Run complete
- **WHEN** the last step is resolved
- **THEN** the card shows passed, failed and skipped counts, the plan's handoff text, and Export results and Start screen buttons

#### Scenario: Setup fold
- **WHEN** a step with setup opens for the first time in the run
- **THEN** the Setup fold is open; on a later visit it shows one line that opens on a click

### Requirement: End run from the card
The expanded and collapsed card SHALL offer End run in the shared Menu. Choosing it SHALL ask for confirmation even with no resolved steps. The question SHALL say that recorded results stay and the run cannot resume. Escape or a missing dialog SHALL leave the run active.

#### Scenario: Player confirms
- **WHEN** a run is active and the player chooses End run and confirms
- **THEN** the run ends, the card shows "Run ended" with Export results and Start screen, and Resume and Undo are not offered

#### Scenario: Player cancels
- **WHEN** the player chooses End run and presses Escape on the question
- **THEN** the run stays active and unchanged

#### Scenario: No steps resolved
- **WHEN** the player ends a run with every step pending
- **THEN** the question still appears

### Requirement: Run menu control
During a run, the shared Menu SHALL offer Import, Settings, End run, Clear plan and Results in order. Settings SHALL open the same Home page as /ct settings and preserve the selected plan, step, results and run status. A failed menu SHALL never choose an action. Open notes SHALL block navigation until saved or cancelled.

#### Scenario: Menu items
- **WHEN** a run is active and the player clicks the Menu control
- **THEN** the menu shows Import, Settings, End run, Clear plan and Results in that order

#### Scenario: Return to an active plan
- **WHEN** the player selects Settings after recording a result
- **THEN** the settings window opens on Home
- **AND** closing it leaves the same run, current step and results in place

### Requirement: A Categories window lists every category
The movable Categories window SHALL show the category title, state in words, and passed, failed and open counts. Use a boxed plus or minus for expansion and More for category actions. The window SHALL show up to 14 rows. A longer list SHALL support wheel scrolling and page buttons with a visible range. Escape SHALL close only the top layer.

#### Scenario: Many categories
- **WHEN** a plan has twelve categories
- **THEN** the window shows twelve rows, each with its color and state in words

#### Scenario: Long list
- **WHEN** a plan has twenty categories
- **THEN** the window shows fourteen, says which it shows, and the mouse wheel moves the list

## REMOVED Requirements

### Requirement: The import window uses the AceGUI frame
**Reason**: The shared native controller now covers import.
**Migration**: Keep /ct import and saved plans. Use a bounded paste field and the existing validation.

## ADDED Requirements

### Requirement: Shared presentation and secure actions
The addon SHALL present import, category selection, notes and the checklist with LTT controls. The protected Run button SHALL remain a host-owned sibling. A failed UI request SHALL never grant a verdict or run a command.

#### Scenario: Invalid import
- **WHEN** the player submits invalid input
- **THEN** the draft and the current run remain intact

#### Scenario: Run changes during combat
- **WHEN** the owner changes during lockdown
- **THEN** no protected placement or attribute change occurs in combat and only the current owner can bind after combat
