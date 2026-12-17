## Context
Era supplies the three names. Current season and guild preference APIs establish related boolean conventions.

## Goals
Preserve false, missing values and independent season formats.

## Decisions
Use the existing arena team gate for roster settings. Leave explicit member filters and selection unchanged.

## Risks
Native signatures remain unverified. Retain empty reporting for unmatched calls and chosen reporting for configured behavior.

## Non-Goals
Live roster refresh, persistence and native signatures remain outside this fixture (#547).
