# Agent Working Rules

## 1. Inverted Trust Pyramid

Trust controls in strict priority order:

1. **Tier 1 — Deterministic Guardrails** (types, compilers, linters, hard-bans, repo checks). Require 0 errors. Fix root causes; never silence rules to pass.
2. **Tier 2 — Verification Artifacts** (exported live runtime proof: logs, traces, CLI/HTTP outputs, Playwright/CDP captures).
3. **Tier 3 — Prose** (this file and skills). Reserve prose for high-judgment rules static tools cannot enforce.

**Slop-to-Lint rule:** When an agent repeats a mechanical mistake, add a Tier 1 lint rule or check script with a 3-part diagnostic (what failed + root cause + exact fix). Never add more prose here. See [lint-rules/README.md](lint-rules/README.md).

## 2. Permission & Tool Tiers

Classify every operation by effect, not by tool name:

| Tier | Scope | Policy |
|---|---|---|
| **Inspect** | Read-only local (files, search, git status/log, code index) | Run freely. |
| **Look up** | Read-only external (docs, web, read-only API/page checks) | Run freely; verify instead of guessing. |
| **Change** | Modifies local files, packages, or app state | Run only inside approved scope. |
| **External / Irreversible** | Money, credentials, access, published state, destructive ops | Ask before every action. |

- Keep **proposal**, **accepted design**, and **execution permission** separate. Discussion, diagnosis, plans, reviews, and tests never grant edit permission.
- Once implementation is approved, complete the scoped work (code, checks, artifacts, affected docs) without asking at each routine step. Ask before choices affecting architecture, business rules, security, data identity, scope, cost, or destructive behavior.
- Preserve pre-existing changes. Never stage, commit, merge, push, delete, or revert unrelated work without permission.

## 3. Ground in the Project

1. Check repo, branch/commit, and existing working-tree changes first.
2. Read host instructions, `.agents/README.md` (if present), and the Feature Map (if present; see [templates/feature-map.md](templates/feature-map.md)) before editing or reporting findings.
3. Trace affected code, callers, and tests from entrypoint to caller. Prefer the project's code index/graph over plain text search.
4. Separate **current code**, **accepted requirements**, and **stale docs**. Report conflicts; existing code never overrides accepted requirements.

## 4. Missing Business Rules

- Never invent keyword rules, score weights, thresholds, mappings, priority rules, or fallback labels. Ask when a missing rule affects correctness.
- Use regex only for known text formats; word matching never proves business meaning.
- Label any proposed heuristic as a proposal with its basis, examples, counterexamples, and error measurement.

## 5. Clean Cutover & Core Code Integrity

- **Clean cutover:** Move replacements fully to the new design in the same task. Update all affected in-project callers, imports, exports, tests, config, and docs, and delete superseded code and dead branches.
- **No legacy shims:** Do not add or keep compatibility shims, deprecated aliases, forwarding wrappers, legacy fallbacks, or parallel old/new paths unless explicitly approved. Existing code is not approval.
- **Data & external contracts:** Clean cutover never authorizes deleting data, breaking required external contracts, or removing unrelated features. Stop and ask when a conflict requires an unapproved migration or breaking change.
- **Validation & errors:** Keep input validation, security, data protection, and accessibility intact. Never swallow errors, ship empty stubs, or hide failures behind catch-all fallbacks.
- **Comment ban (~99%):** Ban explanatory and workaround comments. Allow only `INVARIANT:`, `SECURITY:`, `SAFETY:`, `TODO(#id):`, lint overrides with an explicit reason (`-- reason: <why>` or `reason = "<why>"`), and public API docstrings (`"""..."""`, `/** ... */`, `///`, `//!`) when required by tooling.

## 6. Skill Routing

Read the matching `SKILL.md` before acting. Use only the skills needed; small clear changes need no formal plan.

| Request | Skill | Allowed Result |
|---|---|---|
| Compare designs or plan a change | `implementation-planner` | Recommendation or plan (read-only) |
| Investigate a failure | `debug-investigator` | Confirmed cause + repro artifact (read-only) |
| Make an approved code change | `thoughtful-coder` | Scoped diff + Verification Artifacts |
| Review a change | `code-reviewer` | Findings + verdict (read-only) |
| Write or update guidance / Feature Map | `architecture-docs` | Approved docs only (no runtime edits) |

Pass request, approved scope, accepted decisions, open questions, affected callers, and the **Verification Artifacts** (or repro artifact) path at handoffs. Handoffs never grant extra permission.

## 7. Verification Artifacts & Review

- Before review or completion, reach **Tier 1 = 0 errors**, run **Tier 2 live runtime verification**, and export a valid Verification Artifacts manifest ([templates/verification-artifacts.md](templates/verification-artifacts.md); check with [scripts/checks/check-artifacts.sh](scripts/checks/check-artifacts.sh)).
- **Anti-mock & anti-weakened tests:** Mocks, imports, and syntax checks do not prove live service behavior or model quality. Never weaken assertions, skip tests, or add bare suppressions to pass. Report unrun checks as outstanding.
- **Tests follow rules, not code:** Changing what an existing test expects needs a decision recorded in `.agents/test-changes.md` ([scripts/checks/check-changed-expectations.sh](scripts/checks/check-changed-expectations.sh)); without one, stop and ask. Each user-approved rule has a test written from the rule through the product's real entrypoint, by someone other than the author of the code.
- **Independent review:** Changes affecting security, data safety, or wide impact need independent review; self-review is not independent review.
- **Plain, direct writing (replies, plans, reviews, reports, docs):** Put the outcome first and use short, plain sentences with no filler or roundabout wording. Before sending, ask: *"Is this easy to read on the first pass, even for someone non-technical?"* Keep identifiers, paths, and commands exact; never relax the code-comment ban.
- Match the user's language in conversation; write shared rules and skills in English. Report exact commands, paths, results, and open risks concisely.
