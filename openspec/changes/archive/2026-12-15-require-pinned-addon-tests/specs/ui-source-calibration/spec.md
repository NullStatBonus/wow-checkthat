## ADDED Requirements

### Requirement: Require pinned sources in addon tests on request

With `ct test --ui-source`, the runner SHALL verify the selected client checkouts before execution, require positive provider counts across selected test loads and fail on reported source errors. The result SHALL identify each checked commit.

#### Scenario: Only Era is selected
- **WHEN** a valid Era checkout is configured and the author requests only Era
- **THEN** the test can run without a Forever checkout and reports the Era commit

#### Scenario: A test has no source providers
- **WHEN** a selected test loads no Blizzard Lua providers while another test loads them
- **THEN** the source gate fails even if the addon assertions pass
