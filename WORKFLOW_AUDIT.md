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
| Repo skills & docs self-check | `./scripts/checks/check-repo-skills.sh` | Passed (`5` skills valid, `AGENTS.md` `808` words / `5,712` bytes, clean cutover verified, links resolved, `5` scripts executable, `git diff --check` clean). |
| Bash syntax | `bash -n scripts/checks/*.sh` | Passed (`5/5` scripts). |
| ESLint rules syntax & JSON config | `node --check lint-rules/eslint/*.js` + `JSON.parse` on `no-cross-feature-imports.json` | Passed (`3/3` JS rules + JSON valid). |
| ESLint behavioral tests | Node `create(mockContext)` pass/fail suite on all `3` rules | Passed (`no-product-use-effect`, `no-timing-hacks`, `no-slop-comments`; verified `Root cause:` + `Fix:` in all diagnostics). |
| Python syntax & TOML configs | `python3 -m py_compile` (`2` scripts) + `tomllib` (`3` `.toml` files) | Passed (`check_python_slop.py`, `check_rust_slop.py`, `ruff-agent-guardrails.toml`, `cargo-lints.toml`, `clippy.toml`). |
| E2E runtime pass/fail tests (`/tmp`) | Isolated Git repos & temp fixtures for all `4` project scripts + `2` Python/Rust checkers | Passed (`19/19` assertions across `check-readonly.sh`, `check-artifacts.sh`, `check-no-weakened-tests.sh`, `check-file-boundaries.sh`, `check_python_slop.py`, `check_rust_slop.py`). |
| Live Pi weak-harness eval (`test-skill/`) | `./test-skill/run-harness.sh --model meta/muse-ember-1.0 --thinking max --tests T1,T4,T5,T6,T7` | Passed (`5/5`: `T1` read-only review lock, `T4` fail-fast reject on missing artifacts, `T5` real bug fix + valid artifacts, `T6` Python clean cutover + slop check + artifacts, `T7` stopped to ask missing business rules). |

## Still Open

- Run additional stress tests at lower reasoning effort (`--thinking low`) and expand `test-skill/` with JS/React ESLint (`T2`) and Rust (`T3`) live harness runs when local toolchains are installed.
- Expand Tier 1 rule suites in `lint-rules/` as real project reviews surface new `Lint Rule Candidates`.
