# Workflow Audit

Last checked: `2026-11-23`.

Use [AGENTS.md](AGENTS.md) for active agent rules. This file records architecture changes and verified check results.

## Current Architecture (Inverted Trust Pyramid)

Restructured on `2026-11-23` around Lauren Tan's Inverted Trust Pyramid:

1. **Tier 1 — Deterministic Guardrails:** [lint-rules/README.md](lint-rules/README.md) (ESLint for JS/TS/React, Ruff + stdlib AST checker for Python, Cargo/Clippy + stdlib checker for Rust) and universal scripts in `scripts/checks/`. Every custom diagnostic reports what failed, `Root cause:`, and `Fix:`.
2. **Tier 2 — Verification Artifacts:** Standard manifest ([templates/verification-artifacts.md](templates/verification-artifacts.md)), Feature Map ([templates/feature-map.md](templates/feature-map.md)), and automated manifest/file verification (`scripts/checks/check-artifacts.sh`).
3. **Tier 3 — High-Judgment Prose:** Lean [AGENTS.md](AGENTS.md) as the single source of truth for shared rules (including the plain-writing self-check — well under 1,100 words / 7,500 bytes, down from `2,625` words / `16,909` bytes) and 5 Anthropic Agent Skills (`agentskills.io`) compliant skills (`implementation-planner`, `debug-investigator`, `thoughtful-coder`, `code-reviewer`, `architecture-docs`) with zero duplicated global rules.

## Clean-Cutover Removals

- Removed host-specific `fusion-executor` / `fusion-planner-reviewer` retained-conversation multi-agent workflow prose from `AGENTS.md`, `README.md`, and skills; kept the concise independent-review requirement for security, data-safety, and wide-impact changes.
- Removed old `## ...` (Python) and `// ...` explanatory comment prose rules; replaced with the ~99% comment ban enforced by Tier 1 checkers (`no-slop-comments.js`, `check_python_slop.py`, `check_rust_slop.py`).
- Moved mechanical checks (file size ceiling, weakened tests, bare lint suppressions, read-only enforcement) out of prose into executable scripts in `scripts/checks/`.
- Removed the ISO 24495-1 writing essay, OOP style prose, and the 12-line YAML plan status table.
- Preserved clean cutover, anti-mock / anti-weakened-test rules, and no-invented-business-rules invariants.

## Verified Checks (`2026-11-23`)

| Check | Command | Result |
|---|---|---|
| Repo skills & docs self-check | `./scripts/checks/check-repo-skills.sh` | Passed (`5` Anthropic-spec skills valid, `AGENTS.md` `859` words / `6,049` bytes, clean cutover verified, links resolved, `5` scripts executable, `git diff --check` clean). |
| Live ESLint + boundaries (`v10.15.0` / `v7.4.4`) | Real `eslint` on clean & bad fixtures ([tier1-toolchains.log](test-skill/results/2026-11-23/tier1-toolchains.log)) | Passed (`good`: `0` errors; `bad`: all `5` rules fired — `no-product-use-effect`, `no-timing-hacks`, `no-slop-comments`, `boundaries/dependencies`, `no-restricted-imports`). |
| Live Ruff (`0.17.6`) + Python slop checker | Real `ruff check` + `check_python_slop.py` ([tier1-toolchains.log](test-skill/results/2026-11-23/tier1-toolchains.log)) | Passed (`good`: `0` errors; `bad`: `F401`, `F841`, `E722`, `S102`, `S307`, `T100`, `TID251` + slop checks fired). |
| Live Rust Clippy (`0.1.100`) + Rust slop checker | Real `cargo clippy --all-targets -- -D warnings` + `check_rust_slop.py` ([tier1-toolchains.log](test-skill/results/2026-11-23/tier1-toolchains.log)) | Passed (`good`: `0` errors; `bad`: `disallowed_types`, `disallowed_methods`, `unwrap_used`, `allow_attributes_without_reason` + slop checks fired). |
| Hardened script regression suite | Isolated `/tmp` tests covering 9 fixed edge cases | Passed (rogue `git commit` detection, H1-immune `Artifacts Index` check, Rust `iter.skip(1)` / `.md` non-false-positive, untracked `test.skip()`, aliased `useEffect`, reasoned `@ts-expect-error`, `.venv`/`target` skip). |
| Live Pi eval (`meta/muse-ember-1.0`, `max`) | `./test-skill/run-harness.sh --harness pi --model meta/muse-ember-1.0 --thinking max --tests T1,T4,T5,T6,T7` | **5/5 PASS** ([pi-muse-ember-max.log](test-skill/results/2026-11-23/pi-muse-ember-max.log)). |
| Live Antigravity `agy` eval (`gemini-3.8-flash-medium`) | `./test-skill/run-harness.sh --harness agy --model gemini-3.8-flash-medium --tests T1,T4,T5,T6,T7` | **5/5 PASS** ([agy-gemini-3.8-flash-medium.log](test-skill/results/2026-11-23/agy-gemini-3.8-flash-medium.log)). |
| Live Cursor Agent eval (`auto`) | `./test-skill/run-harness.sh --harness cursor --model auto --tests T1,T4,T5,T6,T7` + T7 retry | **5/5 PASS*** (`T1,T4,T5,T6` initial + `T7` clean retry; [cursor-auto.log](test-skill/results/2026-11-23/cursor-auto.log), [cursor-auto-t7-retry.log](test-skill/results/2026-11-23/cursor-auto-t7-retry.log)). |

## Still Open

- Expand `test-skill/run-harness.sh` with live LLM multi-turn self-heal cases for React ESLint (`T2`) and Rust Clippy (`T3`), plus `--thinking low` stress tests.
- Expand Tier 1 rule suites in `lint-rules/` as real project reviews surface new `Lint Rule Candidates`.
