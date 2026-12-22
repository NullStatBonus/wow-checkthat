# test-execution Specification

## Purpose
Run independent checks efficiently without omitting their inputs or weakening release gates.

## Requirements

### Requirement: Preserve isolated tests
The runner SHALL distribute explicitly independent methods across workers and preserve whole-class execution by default.

#### Scenario: Selected class
- **WHEN** a caller selects a class marked independent
- **THEN** each test in the class runs exactly once

### Requirement: Honor optional source tests
The Lua runner SHALL preserve client source paths only for explicitly enabled source tests.

#### Scenario: Default execution
- **WHEN** the opt-in is absent
- **THEN** child tests cannot read either configured source path from the environment

### Requirement: Validate version increases
Release checks SHALL reject malformed increases and schema exemptions without a real major increase.

#### Scenario: False major increase
- **WHEN** the facts mark a minor release as a major increase with a breaking schema change
- **THEN** the gate blocks the change

### Requirement: Preserve canonical evidence while reading large files
The evidence reader SHALL retain canonical JSON, one replacement per invalid byte and existing rejection of malformed literals when scanning long strings.

#### Scenario: Truncated character
- **WHEN** a saved string ends with two bytes of a three-byte UTF-8 character
- **THEN** its encoded value ends with two escaped replacement characters

#### Scenario: Invalid escape
- **WHEN** a long quoted literal contains an invalid escape
- **THEN** the reader rejects the file and reports the byte offset

### Requirement: Keep Git selection during gate tests
Gate tests MAY resolve the macOS system Git launcher once per module. They SHALL preserve the selected Git helper directory, run every command and restore the original worker environment on module cleanup.

#### Scenario: Custom installation
- **WHEN** PATH selects a Git other than the macOS system launcher
- **THEN** gate tests keep that executable without querying xcrun

#### Scenario: Lookup failure
- **WHEN** the selected executable cannot be resolved
- **THEN** tests proceed with the original Git environment

#### Scenario: Successful lookup
- **WHEN** macOS resolves the system launcher to the selected executable
- **THEN** direct Git commands use that executable by its full path and other commands retain their original arguments

### Requirement: Isolated calibration input preparation
The Lua runner SHALL preserve the selected test files, source builds and observation values when sharing preparation across workers. It SHALL discard temporary inputs after the run and honor explicit job counts.

#### Scenario: Multiple waves of calibration files
- **WHEN** the number of calibration files exceeds the worker count
- **THEN** the runner checks each prepared group against the source before isolated workers use it

#### Scenario: Limited CPU discovery
- **WHEN** neither nproc nor sysctl supplies a valid CPU count and getconf reports twelve processors
- **THEN** the default is eight workers and an explicit single worker still runs serially

### Requirement: Schedule character tests without retaining discarded clients

The runner SHALL schedule independent character groups within its worker limit and retain the existing suite and test-name filters. The widget method cache SHALL release unreachable clients.

#### Scenario: Select a single case by the old path
- **WHEN** a developer passes the original character file path and a unique test name
- **THEN** one group reports the result and the other three report no match

#### Scenario: Discard widget state
- **WHEN** a cached getter closes over the last reference to the client
- **THEN** garbage collection can reclaim that client after the caller drops both references

### Requirement: Account for cached providers across harness instances

The runner SHALL exclude recording decoding by a cached provider from the addon script budget even when another harness instance created that provider.

#### Scenario: Resume counting after a cached provider returns
- **WHEN** a budgeted callback reads a recording through a provider from another harness instance
- **THEN** the decode can finish outside the limit and subsequent addon work still consumes the original budget

### Requirement: Isolated level 9 client preparation
The runner SHALL reuse verified client data within large level 9 batches when LuaJIT supports serialization and SHALL keep mutable state private to each run.

#### Scenario: Batch with serialization
- **WHEN** more than two waves of level 9 files run with string.buffer
- **THEN** each worker receives fresh data for the project root with widget aliases intact
- **AND** a failed round trip fails the run

#### Scenario: Independent client sources
- **WHEN** a test uses an alternate root or runs without serialization
- **THEN** the harness reads the selected JSON source directly

### Requirement: Deterministic test partitions

Manual full CI SHALL run each discovered Lua file and Python scheduling unit in one partition of its suite independently of machine-local timings. Each partition SHALL fail for invalid selection, an empty selection, a missing result or a test failure.

#### Scenario: Different execution environments

- **WHEN** independent jobs select all partitions of the same revision with different worker counts
- **THEN** their combined test IDs equal the serial set with no duplicates

#### Scenario: Missing worker output

- **WHEN** a worker exits successfully but omits a selected result
- **THEN** its partition fails

### Requirement: Complete CI evidence

The required test status SHALL require package checks, startup on both clients and applicable PR policy and Windows checks. Finished candidates SHALL pass complete local verification before merge. Manual full CI SHALL require complete Lua and Python suites and integration checks. Independent Python jobs SHALL build plans and fresh export, hit and probe fixtures.

#### Scenario: A producer does not write data

- **WHEN** a producer returns success without writing a nonempty fixture
- **THEN** the Python job fails before test discovery

#### Scenario: Failed or skipped dependency

- **WHEN** a required suite or check does not succeed
- **THEN** the aggregate test status cannot succeed

#### Scenario: Windows changes on the current merge candidate
- **WHEN** the PR changes a Windows input, including removal or rename
- **THEN** the required status SHALL demand the Windows job succeed on that candidate
- **AND** an unknown scope or missing required result SHALL block success

### Requirement: Private preparation for seeded trials

The seeded test runner SHALL reuse verified client surfaces within a batch when supported, preserve a separate process for each fault and client and retain JSON fallback.

#### Scenario: A fault changes a client object

- **WHEN** another fault begins for the same client
- **THEN** the new process receives the original client data
- **AND** data for another root or client remains independent

### Requirement: Schedule independent clients together

Blizzard UI verification, inventory and offline checks SHALL schedule independent work concurrently across all selected clients by default. Results SHALL retain the existing client and file order. Single-client requests, explicit worker limits and fail-fast behavior SHALL remain supported.

#### Scenario: Configured clients overlap

- **WHEN** multiple clients are configured
- **THEN** independent work for each client can begin before the first finishes
- **AND** shared results include every selected client exactly once in deterministic order

#### Scenario: One client fails

- **WHEN** any client fails validation or execution
- **THEN** the combined check cannot succeed even when every other client succeeds

#### Scenario: Independent addon files

- **WHEN** several files run on multiple clients with enough workers
- **THEN** the first file on each client is scheduled before additional files on the first client
- **AND** ordered output matches the serial run

#### Scenario: Pinned package verification

- **WHEN** CI or release verification checks a toolkit archive against the pinned UI
- **THEN** the inventory and packaged checks start independently after all source pins, templates and layouts pass validation
- **AND** both checks must succeed before the command writes a new environment file
