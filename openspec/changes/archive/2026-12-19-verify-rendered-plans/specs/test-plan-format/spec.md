## MODIFIED Requirements

### Requirement: Plans are authored as schema-validated YAML
A plan SHALL be one YAML file per addon validated by the published JSON Schema selected by `ct` (`schema/test-plan.schema.json` for 1 or `schema/test-plan-v2.schema.json` for 2). Unknown fields, duplicate step IDs, and unresolved references SHALL fail validation, in the compiler and again in the addon on import.

#### Scenario: Unknown field rejected
- **WHEN** a step contains a field not in the schema
- **THEN** validation fails and names the step ID and field

#### Scenario: Duplicate ID rejected
- **WHEN** two steps share an `id`
- **THEN** validation fails

## ADDED Requirements

### Requirement: Portable visual requirements
The compiler and addon SHALL continue to read v1 and support an explicitly selected plan major 2 with bounded visual requirements and reader revision 6. Only data is stored. Browser actions and results SHALL NOT trigger player commands or complete native checks.

#### Scenario: An unfinished older run exists
- **WHEN** a valid v2 plan arrives with the same card IDs
- **THEN** its requirements survive storage and the previous run retains its v1 plan

#### Scenario: Malformed input
- **WHEN** the version or a v2 requirement is invalid
- **THEN** the reader refuses it before changing the stored plan
