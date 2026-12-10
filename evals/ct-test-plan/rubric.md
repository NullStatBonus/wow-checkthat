# `ct-test-plan` Quality Rubric

Score each generated plan from 0 to 2 on six dimensions (max 12 points). Deterministic checks in `score.py` cover most of dimensions 1, 2, 3, and 6 automatically.

| Dimension | 0 (Poor) | 1 (Mixed) | 2 (Consistent) |
| --- | --- | --- | --- |
| **1. Step breakdown & checkboxes** | Packs multiple actions or results into prose strings; compound steps without request. | Splits most steps, but 1–2 steps still pack multiple sentences into one string. | Every step is one action + one result, or uses a 2–6 item YAML list (`action.text` / `expect`) for checkboxes. Zero multi-instruction warnings. |
| **2. Auto by default** | Leaves steps with unconditional log/fact assertions as manual, or uses >60s absence timeouts without reason. | Automates version/errors, but leaves 1+ logged action steps manual without visual notes. | Every step backed by unconditional log lines, facts, or state probes is `auto: true`. Manual steps exist only for visual/audio/unlogged checks and end with `Press Pass.`. |
| **3. Player framing & simplicity** | Complex sentences (>25 words), slash commands in action text, log words in `expect`, or step-ID references. | Minor framing drift (1 long sentence or inconsistent `expect` ending). | Short active sentences (<=25 words), commands only behind **Run**, `expect` describes only on-screen results, native color codes only. |
| **4. Scope separation** | Tests pure Lua logic in game instead of `offline:` / unit tests, or exceeds size limits (>12 foundation / >25 feature). | Separates most logic, but includes 1 trivial unit-testable step in game. | Pure logic lives in `offline:` (level 9) or unit tests; in-game steps test only real game events, UI, sound, `/reload`, or saved variables. |
| **5. Evidence fidelity** | Invents log lines or facts not in addon source, or asserts a step's own result press. | Uses real lines, but misses an obvious existing log line or fact. | Every asserted log line and fact exists in addon source (`ct.py lines` passes with zero misses); unlogged steps are flagged as gaps. |
| **6. Gate compliance** | Fails `ct.py validate` or `replay-flow`, or leaves warnings unfixed. | Passes `validate` with 1+ warnings. | Zero `validate` errors, zero warnings across all checks, and clean `replay-flow` on both clients. |
