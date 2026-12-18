# Design

## Context

The toolchain already isolates Lua workloads in processes. Coverage, UI source and offline commands still wait for one client before submitting another. Source setup and coverage also write shared reports.

## Goals / Non-Goals

Overlap independent work for every selected client. Keep output stable, validate every build and preserve single-client calls. This changes scheduling only. Additional clients still need reviewed pins, census data, TOC rules and model support.

## Decisions

- Derive the work list from configured clients. Submit independent jobs together and consume results in request order. Do not control concurrency with a hardcoded pair of client names.
- Give each worker its own Lua process, paths and result data. Set process-wide environment before concurrent probes. Write combined evidence once after every required result is available.
- Interleave test file dispatch by client. Keep original report order and explicit serial and fail-fast execution.
- Validate every pin and shared template and layout fixture before starting packaged verification. Run that isolated process alongside the inventory. Require both to pass before writing the environment file.
- Compare actual outputs from pinned sources and check overlap with synchronization barriers. Avoid assertions on machine speed.

## Risks / Trade-offs

Concurrent clients use more peak memory. Keep caller-selected worker limits. Do not infer another client's layouts or available features from the two existing pins.

## Verification

With existing local checkouts, the serial source and packaged checks at 2251e2de took 104.56 and 82.76 seconds. The combined run took 126.35 seconds. All 16 inventory files and the packaged report, plan and guide matched byte for byte. These single-run times exclude toolkit construction. The Forever event probe still accounts for most of the inventory time. Further performance work stays under #499 and #1003.
