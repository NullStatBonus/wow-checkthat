# ui-source-calibration Specification

## Purpose
Verify optional UI source paths with representative client dependencies.

## Requirements

### Requirement: Keep family helpers in the utility environment
The loader SHALL run shared utility Lua and its client-family extensions together in TOC order.

#### Scenario: Family extension
- **WHEN** a shared function calls a method supplied by a subsequent family file
- **THEN** the function sees the correct client implementation at runtime

### Requirement: Exercise dependencies under each model
Tests SHALL distinguish source-backed behavior, measured fixtures and hand ports and check the selected behavior.

#### Scenario: Color wrapping
- **WHEN** the UI source delegates text wrapping to the client
- **THEN** the fake client supplies the correctly colored text

#### Scenario: Uniform list
- **WHEN** a view contains three 24-unit rows with zero spacing and three units of total vertical padding
- **THEN** its derived extent is 75 units

#### Scenario: Reused source
- **WHEN** two runs load the same client source within a process
- **THEN** they may reuse indexed files and SHALL have independent Lua state

### Requirement: Calibrate cursor anchors and expose partial tables

Level 9 SHALL scale cursor coordinates by the selected parent and subtract the horizontal inset when replacing region anchors. Coverage SHALL exclude tables with remaining stub methods from answered totals.

#### Scenario: A region follows the cursor
- **WHEN** the cursor is at 200, 100 pixels with scale 2 and a left inset of 10
- **THEN** the new anchor is at 90, 50 relative to the parent bottom left

#### Scenario: Some table methods remain stubs
- **WHEN** a table has both modeled and stub methods
- **THEN** the report classifies the table as partial

### Requirement: Verify author UI source per client
The installed author tools SHALL verify the selected pinned build and detect actual Blizzard Lua providers before reporting availability.

#### Scenario: Mixed providers
- **WHEN** an author requests a source helper and a harness function
- **THEN** preparation reports their separate providers and the client environment setting

#### Scenario: No source providers
- **WHEN** the selected checkout passes Git checks but the harness finds no Blizzard Lua providers
- **THEN** preparation fails and the author skill labels fallback checks as packaged only

### Requirement: Load Forever panel bootstrap functions
Forever SHALL load only the tagged bootstrap files for auction house, trainer and generic trait entry points before panel load.

#### Scenario: Failed request
- **WHEN** the auction house loader reports failure
- **THEN** the bootstrap does not show the auction panel

### Requirement: Inspect the provider inside an addon hook
Level 9 hooks SHALL expose `ctx.uiSourceInstalled(name)` for the current load's exact Blizzard Lua installation record.

#### Scenario: Reload a client with local source
- **WHEN** a helper comes from local Blizzard Lua before and after a reload
- **THEN** each load reports true for that helper

#### Scenario: Use packaged providers
- **WHEN** the source is missing or disabled
- **THEN** the check returns false even if a fallback answers the call

### Requirement: Report configured source installation during execution
Level 9 SHALL report the minimum number of names attributed to Blizzard Lua across configured loads for each client. Zero SHALL prevent HIGH confidence without disabling packaged fallback. Runtime UI errors SHALL retain their origin and omit argument values across tests.

#### Scenario: One source path fails
- **WHEN** one client loads a configured source and the other installs no names
- **THEN** only the latter receives the zero-provider warning and confidence limitation

#### Scenario: Repeated helper failures
- **WHEN** a source helper throws during two addon tests
- **THEN** the combined report counts both failures as source errors and omits private arguments

#### Scenario: Packaged only
- **WHEN** no source is configured
- **THEN** the existing packaged-only confidence rules and output format remain unchanged

### Requirement: Require pinned sources in addon tests on request

With `ct test --ui-source`, the runner SHALL verify the selected client checkouts before execution, require positive provider counts across selected test loads and fail on reported source errors. The result SHALL identify each checked commit.

#### Scenario: Only Era is selected
- **WHEN** a valid Era checkout is configured and the author requests only Era
- **THEN** the test can run without a Forever checkout and reports the Era commit

#### Scenario: A test has no source providers
- **WHEN** a selected test loads no Blizzard Lua providers while another test loads them
- **THEN** the source gate fails even if the addon assertions pass

### Requirement: Require pinned sources for offline plans on request

The offline plan command SHALL accept an opt-in source requirement for level 9. Levels 10 and 11 SHALL always have it. Each selected TOC SHALL identify a matching pinned client and JUnit SHALL identify its commit.

#### Scenario: Both clients load the same helper
- **WHEN** the plan requests both clients and checks a Blizzard helper before and after reload
- **THEN** each client reports its own pin and minimum provider count across loads

#### Scenario: Source comparison fails
- **WHEN** a selected load has no providers or records a source error
- **THEN** the opted-in command reports a failing JUnit case even if plan assertions passed

### Requirement: Named Blizzard UI providers on every load
The test and offline commands SHALL enforce pinned UI source and check each requested --ui-helper name on every load when supplied.

#### Scenario: Partial source installation
- **WHEN** a load installs other Blizzard providers but lacks a requested helper
- **THEN** the command fails and identifies the missing name and load number

### Requirement: Reuse author UI configuration
Author preparation SHALL verify the selected configured checkout and use its resolved path for the provider probe.

#### Scenario: External addon has a configured client
- **WHEN** the addon directory supplies a valid client folder through its environment configuration
- **THEN** preparation verifies that client and checks providers without downloading a second checkout

#### Scenario: Configured path fails verification
- **WHEN** a nonempty client path is missing or invalid
- **THEN** preparation stops before provider probing or downloading another tree

### Requirement: Publish stock window coverage per client
The pinned check SHALL track named Blizzard window, dialog and tab candidates with source locations, load paths, known addon use, tested interactions and limits. It SHALL distinguish disabled or unavailable definitions, unverified candidates, supplied hosts and exercised stock windows. Only exercised behavior may earn functional credit.

#### Scenario: A source update changes coverage
- **WHEN** a selected declaration appears or disappears, a tested host fails to initialize, or a required interaction fails
- **THEN** the pinned check identifies the affected client and fails until the discrepancy is resolved

#### Scenario: A definition is available without stock behavior
- **WHEN** a name occurs only in unselected files, a client census or a supplied test fixture
- **THEN** the report identifies the evidence and does not grant that name stock interaction credit

#### Scenario: A dependent addon attaches to a window
- **WHEN** an addon attaches a control to a supported stock host, closes it and opens it again
- **THEN** checks verify the control identity, callback count and visibility and distinguish synthetic display evidence from native art
