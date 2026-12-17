## MODIFIED Requirements

### Requirement: The bundle ships CTProbe
The skill bundle, the plugin and the toolkit zip SHALL hold `tools/ctprobe/CTProbe`, the development addon that records what the game answers. It SHALL NOT be packaged for CurseForge or Wago.

#### Scenario: The toolkit holds the probe
- **WHEN** `make build-toolkit` runs
- **THEN** `ct-test-plan/ct/tools/ctprobe/CTProbe/CTProbe.lua` and both of its TOC files are in the zip
#### Scenario: Author installation
- **WHEN** an author installs the skill, toolkit or plugin
- **THEN** one CTProbe addon records requested calls and widget behavior without resuming research tasks or loading calibration companions
#### Scenario: Research installation
- **WHEN** a maintainer installs the full probe from the checkout
- **THEN** the shared recorder, research commands and separately installable loader companions remain available
