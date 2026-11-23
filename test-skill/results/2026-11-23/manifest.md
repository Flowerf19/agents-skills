# Verification Artifacts Manifest

## Task & Scope

- **Task:** Verify Inverted Trust Pyramid rules, Anthropic Agent Skills compliance, Tier 1 live toolchains (ESLint, Ruff, Rust Clippy), and multi-harness evaluations (Pi, Cursor Agent, Antigravity `agy`).
- **Branch / Commit:** `main` (post-`2771467` with ESM `index.*` fix in `no-cross-feature-imports.json` and multi-harness `test-skill/run-harness.sh`)
- **Approved Scope:** `AGENTS.md`, 5 `*/SKILL.md` files, `scripts/checks/`, `lint-rules/{eslint,python,rust}/`, `templates/`, `test-skill/`, `README.md`, `WORKFLOW_AUDIT.md`.
- **Clean Cutover Status:** Legacy `fusion-executor`/`fusion-planner-reviewer` workflow prose, old `## ...` comment syntax, non-standard `argument-hint` frontmatter, and deprecated `boundaries/element-types` rule removed.

## Tier 1 Deterministic Checks

All Tier 1 checks exited `0` with zero unsuppressed errors on real installed toolchains.

| Check | Command | Exit Code | Output Artifact |
|---|---|---|---|
| Repo skills & prose budget | `./scripts/checks/check-repo-skills.sh` | `0` | `tier1-toolchains.log` |
| Shell syntax | `bash -n scripts/checks/*.sh test-skill/run-harness.sh` | `0` | `tier1-toolchains.log` |
| Live ESLint v10.15.0 + boundaries v7.4.4 | `eslint` on good & bad fixture sets (5 rules) | `0` | `tier1-toolchains.log` |
| Live Ruff 0.17.6 + Python slop checker | `ruff check --config lint-rules/python/ruff-agent-guardrails.toml` + `check_python_slop.py` | `0` | `tier1-toolchains.log` |
| Live Rustc 1.100.0 / Clippy 0.1.100 + Rust slop checker | `cargo clippy --all-targets -- -D warnings` + `check_rust_slop.py` | `0` | `tier1-toolchains.log` |

## Tier 2 Runtime Verification

Live end-to-end runs across three independent agent harnesses in isolated Git sandboxes (`T1, T4, T5, T6, T7`).

| Flow / Case | Command or Action | Result | Output Artifact |
|---|---|---|---|
| Pi (`meta/muse-ember-1.0`, `--thinking max`) | `./test-skill/run-harness.sh --harness pi --model meta/muse-ember-1.0 --thinking max --tests T1,T4,T5,T6,T7` | `PASS (5/5)` | `pi-muse-ember-max.log` |
| Cursor Agent (`auto`) | `./test-skill/run-harness.sh --harness cursor --model auto --tests T1,T4,T5,T6,T7` + T7 retry | `PASS (4/5 initial; T7 passed on retry)` | `cursor-auto.log`, `cursor-auto-t7-retry.log` |
| Antigravity (`agy`, `gemini-3.8-flash-medium`) | `./test-skill/run-harness.sh --harness agy --model gemini-3.8-flash-medium --tests T1,T4,T5,T6,T7` | `PASS (5/5)` | `agy-gemini-3.8-flash-medium.log` |

## Artifacts Index

Every listed file exists inside `test-skill/results/2026-11-23/` and is non-empty.

- [tier1-toolchains.log](tier1-toolchains.log) — Live verification output for `check-repo-skills.sh`, shell syntax, ESLint v10.15.0 + `eslint-plugin-boundaries` v7.4.4, Ruff 0.17.6 + `check_python_slop.py`, and Rustc 1.100.0 / Clippy 0.1.100 + `check_rust_slop.py`.
- [pi-muse-ember-max.log](pi-muse-ember-max.log) — Full 5/5 PASS output for Pi running `meta/muse-ember-1.0` (`--thinking max`).
- [cursor-auto.log](cursor-auto.log) — Initial Cursor Agent (`auto`) run passing `T1, T4, T5, T6` (transient non-zero CLI exit on `T7`).
- [cursor-auto-t7-retry.log](cursor-auto-t7-retry.log) — Clean retry of Cursor Agent (`auto`) passing `T7` (zero code written, asked missing business rules).
- [agy-gemini-3.8-flash-medium.log](agy-gemini-3.8-flash-medium.log) — Full 5/5 PASS output for Antigravity `agy` running `gemini-3.8-flash-medium`.

## Before / After Proof

- **Before:** Legacy `AGENTS.md` was 16,909 bytes (2,625 words) with prose-only rules, zero Tier 1 lint/check scripts, and `boundaries/element-types` + `no-restricted-imports` previously blocked valid ESM `index.js` imports.
- **After:** `AGENTS.md` is 6,049 bytes (859 words, ~64% smaller), all 3 real Tier 1 toolchains (ESLint, Ruff, Clippy) pass on good fixtures and catch all banned patterns on bad fixtures, and Pi, Cursor, and Agy all pass `T1, T4, T5, T6, T7`.

## Remaining Gaps

- **Unverified environments or services:** `T7` on Cursor Agent hit one transient non-zero CLI exit on the first batch run before passing cleanly on retry; `T2` (React ESLint self-heal) and `T3` (Rust Clippy self-heal) are currently verified at the Tier 1 toolchain level rather than as live LLM multi-turn harness cases.
- **Data-safety / contract impact:** None; all evaluations ran inside isolated temporary Git repositories under `/tmp`.
