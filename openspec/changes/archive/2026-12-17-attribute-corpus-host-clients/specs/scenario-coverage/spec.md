## ADDED Requirements

### Requirement: Attribute usage to the host addon clients
The corpus scan SHALL select host clients from the addon and subaddon TOCs outside recognized embedded library folders. It SHALL still count the libraries for supported clients.

#### Scenario: A dependency supports additional clients
- **WHEN** a Forever host bundles a library targeting both clients
- **THEN** the library TOC does not add the host to the Classic Era ranking
- **AND** the library usage still contributes on Forever

#### Scenario: A separate addon targets both clients
- **WHEN** a sibling addon TOC or standalone library root names both clients
- **THEN** both client declarations are retained for that root

#### Scenario: A login snapshot omits verified optional names
- **WHEN** the Forever player choice module is absent during the login census
- **THEN** the scan recognizes the four previously censused frames and the option mixin declared by the pinned module without assuming they are loaded
