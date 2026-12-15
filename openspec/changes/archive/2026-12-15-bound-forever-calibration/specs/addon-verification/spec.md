## ADDED Requirements

### Requirement: Bounded Forever calibration reads
The probe SHALL isolate manual item and node-list reads from broad scans. The Forever 71346 item refresh SHALL require every bundled full item ID before import and calibration.

#### Scenario: A request times out
- **WHEN** a batch still has missing items after bounded retries
- **THEN** the probe stops issuing requests and retains resumable progress outside the completed readings

#### Scenario: An item is substituted
- **WHEN** the 71346 capture contains the right count but a different set of IDs
- **THEN** import and calibration reject it

#### Scenario: Manual trait read
- **WHEN** a tester requests node lists on Forever
- **THEN** the probe reads each class tree once without inspecting a view configuration or requesting node details

#### Scenario: Frame enumeration fails
- **WHEN** the frame stage has no usable frame list
- **THEN** it preserves previous readings and adds no reload for the empty part
