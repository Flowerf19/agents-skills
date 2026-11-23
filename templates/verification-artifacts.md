# Verification Artifacts Manifest

Copy this file to `.agents/artifacts/manifest.md` (or a task-specific artifacts directory) and replace every `<placeholder>` before requesting review. Validate with `./scripts/checks/check-artifacts.sh <dir>`.

## Task & Scope

- **Task:** `<short summary of approved change>`
- **Branch / Commit:** `<branch-or-sha>`
- **Approved Scope:** `<what is in scope and out of scope>`
- **Clean Cutover Status:** `<superseded paths removed or N/A>`

## Tier 1 Deterministic Checks

All Tier 1 checks must exit `0` with zero unsuppressed errors.

| Check | Command | Exit Code | Output Artifact |
|---|---|---|---|
| Typecheck | `<typecheck command>` | `0` | `<tier1-typecheck.log>` |
| Lint / Guardrails | `<lint command>` | `0` | `<tier1-lint.log>` |
| Custom Repo Checks | `<custom check command>` | `0` | `<tier1-custom.log>` |

## Tier 2 Runtime Verification

Mocks, imports, and syntax checks do not prove live product behavior. Exercise the real flow (CLI, API, browser/CDP/Playwright, or live integration).

| Flow / Case | Command or Action | Result | Output Artifact |
|---|---|---|---|
| Primary happy path | `<runtime command or flow>` | `PASS` | `<runtime-happy.log>` |
| Key failure / edge case | `<failure case command or flow>` | `PASS` | `<runtime-error.log>` |
| Regression suite | `<test command>` | `PASS` | `<tests.log>` |

## Artifacts Index

Every listed file must exist and be non-empty.

- [tier1-lint.log](<tier1-lint.log>) — `<description of Tier 1 output>`
- [runtime-happy.log](<runtime-happy.log>) — `<description of live runtime proof>`

## Before / After Proof

- **Before:** `<reproduction artifact path or observed baseline behavior>`
- **After:** `<post-change artifact path and verified behavior>`

## Remaining Gaps

- **Unverified environments or services:** `<none or explicit list>`
- **Data-safety / contract impact:** `<none or explicit impact>`
