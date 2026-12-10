# `ct-test-plan` Evaluation Suite

Repeatable benchmark for measuring the quality and consistency of plans produced by `skills/ct-test-plan/`.

## Structure

- `scenarios.yaml` — Four representative authoring and revision prompts (`feature-with-log`, `foundation-gate`, `multi-step-workflow`, `revise-after-run`).
- `fixtures/` — Minimal, anonymized addon source and collected run fixtures referenced by `scenarios.yaml`.
- `rubric.md` — Qualitative and quantitative scoring rubric (0–2 per dimension).
- `score.py` — Deterministic CLI scorer that runs `tools/ct.py` validation, all warning checks, `replay-flow`, `lines`, and step-quality metrics.

## How to benchmark a skill change

1. Run each prompt in `scenarios.yaml` against the baseline skill and save the resulting YAML plans to a temporary folder (for example `/tmp/eval-baseline/`).
2. Run the same prompts against the candidate skill and save outputs to `/tmp/eval-candidate/`.
3. Score both folders deterministically:

```sh
python3 evals/ct-test-plan/score.py /tmp/eval-baseline/*.yaml --addon-src evals/ct-test-plan/fixtures/SampleAddon
python3 evals/ct-test-plan/score.py /tmp/eval-candidate/*.yaml --addon-src evals/ct-test-plan/fixtures/SampleAddon
```

Pass `--json` for machine-readable output. Compare `errors`, `warnings`, `quality_warnings`, `auto_ratio`, `checklist_steps`, and `max_sentence_words`, then review any subjective framing details against `rubric.md`.
