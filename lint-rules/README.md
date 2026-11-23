# Tier 1 Deterministic Lint Rules

Mechanical constraints belong in compilers, typecheckers, and linters — not prose. Every rule here follows the **Inverted Trust Pyramid** and prints a 3-part diagnostic so agents fix the real issue on the next turn instead of suppressing the rule.

## 3-Part Lint Message Anatomy

Every custom rule message MUST include:

1. **What failed** — exact symbol, call, comment, or boundary violation.
2. **Root cause** — why this pattern breaks reliability, safety, or architecture.
3. **Fix** — the exact approved alternative or escape hatch.

## Slop-to-Lint Workflow

When an agent repeats the same mechanical mistake:

1. Do **not** add another paragraph to `AGENTS.md`.
2. Capture the recurring failure (from a review `Lint Rule Candidates` section or bug root cause).
3. Add or tighten a Tier 1 rule in the target stack with a 3-part diagnostic.
4. Add a pass/fail test case proving the rule catches the slop and accepts valid code.

## Comment Rule (~99% Ban)

Across all stacks, explanatory and workaround comments are banned. Allowed comments:

- Constraint tags: `INVARIANT:`, `SECURITY:`, `SAFETY:`, `TODO(#id):`
- Reasoned lint overrides: `-- reason: <why>` (JS/TS/Python) or `reason = "<why>"` (Rust)
- Required public API docstrings (`/** ... */`, Python `"""..."""`, Rust `///`, `//!`, `/**`, `/*!`)

---

## JS / TS / React (`lint-rules/eslint/`)

| File | Enforces |
|---|---|
| [no-product-use-effect.js](eslint/no-product-use-effect.js) | Bans `useEffect` / `React.useEffect` outside `allowedPaths` (default `["/primitives/", "/hooks/primitives/"]`). |
| [no-timing-hacks.js](eslint/no-timing-hacks.js) | Bans `setTimeout`, `setInterval`, `requestAnimationFrame` (including `window.*`/`globalThis.*`) outside `["/primitives/", "/timers/"]`. |
| [no-slop-comments.js](eslint/no-slop-comments.js) | Enforces the ~99% comment ban (allows `INVARIANT:`, `SECURITY:`, `SAFETY:`, `TODO(#id):`, reasoned `eslint-disable*`/`@ts-expect-error`/`@ts-ignore`, TS `/// <reference>`, and optional JSDoc). |
| [no-cross-feature-imports.json](eslint/no-cross-feature-imports.json) | Template rules (`no-restricted-imports` + canonical `boundaries/dependencies`) blocking deep cross-feature imports. |

### ESLint Flat Config Setup (`eslint.config.js`)

```js
const noProductUseEffect = require("./lint-rules/eslint/no-product-use-effect");
const noTimingHacks = require("./lint-rules/eslint/no-timing-hacks");
const noSlopComments = require("./lint-rules/eslint/no-slop-comments");

module.exports = [
  {
    plugins: {
      "agent-guardrails": {
        rules: {
          "no-product-use-effect": noProductUseEffect,
          "no-timing-hacks": noTimingHacks,
          "no-slop-comments": noSlopComments,
        },
      },
    },
    rules: {
      "agent-guardrails/no-product-use-effect": "error",
      "agent-guardrails/no-timing-hacks": "error",
      "agent-guardrails/no-slop-comments": ["error", { allowJSDoc: true }],
    },
  },
];
```

Merge the `settings` and `rules` from [no-cross-feature-imports.json](eslint/no-cross-feature-imports.json) into your project's ESLint config when using feature folders (`src/features/*`).

---

## Python (`lint-rules/python/`)

| File | Enforces |
|---|---|
| [ruff-agent-guardrails.toml](python/ruff-agent-guardrails.toml) | Ruff config banning dead imports/vars (`F401`/`F841`), bare/blind `except`, builtin `eval`/`exec` (`S102`/`S307`), debugger calls (`T100`), unused `noqa` (`RUF100`), and `time.sleep` (`TID251`). |
| [check_python_slop.py](python/check_python_slop.py) | Zero-dependency stdlib AST + `tokenize` checker for `time.sleep`, bare/swallowed `except: pass`, and disallowed comments. |

### Python Usage

```bash
ruff check --config lint-rules/python/ruff-agent-guardrails.toml src/ tests/
./lint-rules/python/check_python_slop.py src/ tests/
```

---

## Rust (`lint-rules/rust/`)

| File | Enforces |
|---|---|
| [cargo-lints.toml](rust/cargo-lints.toml) | `[lints.rust]` and `[lints.clippy]` denying `unwrap_used`, `expect_used`, `panic`, `todo`, `unimplemented`, `dbg_macro`, `dead_code`, `unused_imports`, `allow_attributes_without_reason`, `let_underscore_must_use`, `disallowed_methods`, `disallowed_types`, and `too_many_lines`. |
| [clippy.toml](rust/clippy.toml) | Disallows `std::thread::sleep`, `tokio::time::sleep`, `std::process::exit`, `LinkedList`, and raw `std::sync::Mutex` with 3-part reasons + `too-many-lines-threshold`. |
| [check_rust_slop.py](rust/check_rust_slop.py) | Zero-dependency stdlib checker for non-approved comments, bare `#[allow(...)]` without `reason = "..."`, and bare `#[ignore]` without a reason string. |

### Rust Usage

Copy `[lints.rust]` and `[lints.clippy]` from [cargo-lints.toml](rust/cargo-lints.toml) into your `Cargo.toml` (or workspace `Cargo.toml`), copy [clippy.toml](rust/clippy.toml) to the repository root, and run:

```bash
cargo clippy --all-targets --all-features -- -D warnings
./lint-rules/rust/check_rust_slop.py src/ tests/
```
