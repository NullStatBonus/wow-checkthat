## Context
The bundled harvest and I6 overlap for 17,593 Era and 20,280 Forever items. Three Forever bind types differ from the version-only harvest.

## Goals
Use all seven observed fields without duplicating the recorded catalog. Keep named fixtures and previous levels independent.

## Decisions
On the first item lookup, select the single complete I6 capture for the current build. Apply it to the bundled harvest before later fixture data. Keep the cache separate by build. Prefer build-specific bind types. Verify every captured item and exercise sales and stack queries separately.

## Risks
Fourteen Forever harvest rows lack I6 observations. Retain their previous data. An exact price does not prove server acceptance of a transaction.

## Non-Goals
No new live collection or general price estimates. Other unverified behavior remains in #494.
