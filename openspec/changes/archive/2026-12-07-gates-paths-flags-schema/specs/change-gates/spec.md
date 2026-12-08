# Spec Delta

## MODIFIED Requirements

### Requirement: Versioned schemas change only by addition
The gate SHALL block a change that removes a property, changes a property's type, adds a name to a `required` list in `schema/*.json`, or limits a schema that accepted anything (`true`, or an absent `additionalProperties` or `unevaluatedProperties`), unless the same change raises the TOC major version.

#### Scenario: Removed key
- **WHEN** a property is removed from `schema/run-results.schema.json` and the major version is unchanged
- **THEN** the gate blocks and names the JSON path of the property

#### Scenario: Added optional key
- **WHEN** a new optional property is added to `schema/test-plan.schema.json`
- **THEN** this rule does not block

#### Scenario: Schema closed against new keys
- **WHEN** `additionalProperties: false` is added to an object schema in `schema/test-plan.schema.json` that had none, and the major version is unchanged
- **THEN** the gate blocks and names the JSON path of `additionalProperties`
