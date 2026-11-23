# Workflow Audit

Last checked: `2026-11-23`.

Use [AGENTS.md](AGENTS.md) for active agent rules. This file records architecture changes and verified check results.

## Current Architecture (Inverted Trust Pyramid)

Restructured on `2026-11-23` around Lauren Tan's Inverted Trust Pyramid:

1. **Tier 1 — Deterministic Guardrails:** [lint-rules/README.md](lint-rules/README.md) (ESLint for JS/TS/React, Ruff + stdlib AST checker for Python, Cargo/Clippy + stdlib checker for Rust) and universal scripts in `scripts/checks/`. Every custom diagnostic reports what failed, `Root cause:`, and `Fix:`.
2. **Tier 2 — Verification Artifacts:** Standard manifest ([templates/verification-artifacts.md](templates/verification-artifacts.md)), Feature Map ([templates/feature-map.md](templates/feature-map.md)), and automated manifest/file verification (`scripts/checks/check-artifacts.sh`).
3. **Tier 3 — High-Judgment Prose:** Lean [AGENTS.md](AGENTS.md) (`808` words, `5,712` bytes — down from `2,625` words / `16,909` bytes) and 5 focused skills (`implementation-planner`, `debug-investigator`, `thoughtful-coder`, `code-reviewer`, `architecture-docs`).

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

## Still Open

- Live multi-session LLM runs against the restructured Inverted Trust Pyramid prompts have not yet been executed; results above cover deterministic tooling, scripts, and rule behavior only.
- Expand Tier 1 rule suites in `lint-rules/` as real project reviews surface new `Lint Rule Candidates`.
