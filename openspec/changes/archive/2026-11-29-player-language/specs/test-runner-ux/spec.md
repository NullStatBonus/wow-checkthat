## MODIFIED Requirements

### Requirement: Card layout hierarchy
The card SHALL show, top to bottom: a header with the current step number and the close and collapse controls; a thin progress bar filled by resolved steps; the step title as the strongest text, heavier than any other text on the card; a Setup line (when the step has setup, or a preamble or section intro applies) that folds; Do, as a sentence or as one checkbox for each listed action, with the step's commands in read-only boxes and the Run button next to the first; Expect, as a sentence or one short line for each listed result; the checks list under a small "Automatic checks" heading when the step has required assertions; an amber evidence line only when evidence is missing; an "Add note" control; and a pinned row with Pass, Partial, Fail, Skip and Undo. Collapsed, the card SHALL be a one-line strip with the step title and the step number.

#### Scenario: Unverified step
- **WHEN** a Pass has missing required evidence
- **THEN** the card stays on the step, keeps Do and Expect visible, and shows an amber line with the reason and one recovery action

#### Scenario: Run complete
- **WHEN** the last step is resolved
- **THEN** the card shows passed, failed and skipped counts, the plan's handoff text, and Export results and Start screen buttons

#### Scenario: Setup fold
- **WHEN** a step with setup opens for the first time in the run
- **THEN** the Setup fold is open; on a later visit it shows one line that opens on a click

### Requirement: The card says who checks the step
A step with at least one required assertion SHALL show its checks list under a small green "Automatic checks" heading; an auto step's heading SHALL read "Automatic checks (CheckThat records the result)". A result that CheckThat recorded SHALL read "Recorded: <result> (by CheckThat)" when the player goes back to it. A step without required assertions SHALL show no heading and no banner.

#### Scenario: Auto-checked step
- **WHEN** a step has a required assertion
- **THEN** the green heading shows above the checks list, under Expect

#### Scenario: Player step
- **WHEN** a step has no required assertion
- **THEN** no banner and no heading shows

### Requirement: Live checks
While a step with required assertions is open, the card SHALL list each required check by its label and update the list at least twice a second: a green check when met, a waiting icon while not, a red mark when contradicted, and "(checked when the step gets its result)" for a check judged only at the result (an absence, an upper-bound count), whichever way the result comes. When all are met the card SHALL say so. Showing the list SHALL record nothing.

#### Scenario: Check ticks
- **WHEN** the awaited log line appears
- **THEN** the check turns green without any button press

### Requirement: Results screen leads back to the main window
The run-complete screen SHALL offer Export results and Start screen. Start screen SHALL return the floating card to its start screen, showing the finished run's plan with Start run and Import a plan, and SHALL NOT open the settings window. The screen SHALL NOT offer a Reload button. When the last step asked for a reload share point, its text SHALL tell the player to type `/reload`. Its text SHALL start with "Type /reload or log out to save this run." and then name Export results as the way to copy a results string to share.

#### Scenario: Back to start
- **WHEN** the run is complete and the player presses Start screen
- **THEN** the card shows the plan ready with Start run and Import a plan, and no settings window opens

#### Scenario: Reload share point
- **WHEN** the last step asked for a reload share point and the run is complete
- **THEN** the results screen says to type `/reload` and shows no Reload button

### Requirement: End run from the card
The card header SHALL offer a menu, labeled "Menu",, in both the expanded and the collapsed card, with an "End run..." item. The menu SHALL use the game's context menu when it exists, then the older dropdown, then a plain button in the same place. Choosing End run SHALL ask for confirmation first, including when no step is resolved. The question SHALL say that recorded results are kept and that the run cannot resume. Escape or a missing dialog SHALL leave the run active.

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
The card header SHALL show a visible "Menu" control with a dropdown arrow and a hover highlight while a run is active. The whole control SHALL open the menu. The control SHALL NOT say "Run", which names only the button that runs a step's commands. The menu SHALL list "Import...", "End run..." and "Clear plan..." in that order. Where the game has no menu API, a click SHALL keep its direct End run question.

#### Scenario: Menu items
- **WHEN** a run is active and the player clicks the Menu control
- **THEN** the menu shows Import, End run and Clear plan, in that order

### Requirement: Ended screen after Clear plan
The ended-run screen SHALL keep "Export results" as its first button. When no plan is loaded, it SHALL offer "Import a plan" in place of "Start screen". That button SHALL open the import box.

#### Scenario: Import after Clear plan
- **WHEN** the player cleared the plan and the ended screen shows
- **THEN** Export results comes first, and Import a plan opens the import box

### Requirement: The start screen lists what a plan reads
Under the step count, the start screen SHALL list the globals that the plan's log sources, `global-value` checks and `frame-text` checks read, sorted, at most six and then "and N more", as "Reads: <names>. A results string can include what they hold." The commands the plan may offer SHALL follow on their own line as "Run buttons: <list>.", and the commands it does not offer on the next line as "No Run button, as the addon has not registered them: <list>." A plan that reads none SHALL show no line. A `frame-shown` check SHALL NOT be listed. Names SHALL be cut to 40 characters with `|` doubled.

#### Scenario: A plan that reads a log
- **WHEN** a plan with a log source on `KeepThatDB` is ready to start
- **THEN** the start screen says "Reads: KeepThatDB. A results string can include what they hold."

#### Scenario: A plan that reads a frame's text
- **WHEN** a plan has a `frame-text` check on `MerchantFrame`
- **THEN** the list names `MerchantFrame`

#### Scenario: A plan that reads nothing
- **WHEN** a plan has no log source, no `global-value` check and no `frame-text` check
- **THEN** the start screen shows no such line

### Requirement: Collapsed header layout
In the collapsed card the step counter SHALL sit immediately left of the collapse and close buttons. It SHALL NOT overlap the Menu control. The counter SHALL show the current step and total while stepping, and resolved steps and total once the run has ended.

#### Scenario: Counter and menu
- **WHEN** the card is collapsed during a run
- **THEN** the Menu control and the counter do not overlap, and a click on the control opens the menu

## ADDED Requirements

### Requirement: Result buttons say what each result means
Pass, Partial, Fail and Skip SHALL keep their one-word labels and SHALL show a tooltip on hover: "The step worked as expected.", "The step mostly worked, with a small problem.", "The step did not work as expected." and "You cannot test this step now." The tooltip SHALL hide when the pointer leaves the button.

#### Scenario: Hover Partial
- **WHEN** the player points at Partial
- **THEN** a tooltip says "The step mostly worked, with a small problem." and it hides when the pointer leaves

### Requirement: The unverified line gives the reason in the player's words
The amber unverified line SHALL show a translated sentence for each reason Evidence gives, including reasons that carry a value (a sequence item, a count, a capture name, a pattern that cannot run, a log that rolled over). A hint to turn on a debug log SHALL name the addon under test, with `|` doubled. A reason with no sentence SHALL read "check /ct log for details". The debug log and the report SHALL keep the English reason.

#### Scenario: No new log lines
- **WHEN** a step of a plan for MyAddon is unverified because its log has no new lines
- **THEN** the card says "no new log lines from MyAddon; check that its debug log is on"

#### Scenario: A sequence stops
- **WHEN** a sequence check stops at item 2
- **THEN** the card says "line 2 of the sequence did not appear"

#### Scenario: A reason the card does not know
- **WHEN** a newer reason has no sentence
- **THEN** the card says "check /ct log for details"

### Requirement: Card chat and hints say what the player does next
A result press during the pause SHALL print "The card now shows the next step. That press recorded no result." The macro message SHALL read "Macro <name> is ready. Type /macro, drag it to an action bar, and click it." The import box hint SHALL read "Paste a plan string that starts with !CT1!, or select one in Choose a plan."

#### Scenario: A press during the pause
- **WHEN** the player presses Pass while the card shows the last result
- **THEN** chat says that press recorded no result, and the next step has none
