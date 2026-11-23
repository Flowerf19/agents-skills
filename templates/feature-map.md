# Feature Map

Keep this map as the live index of user-facing features, owning modules, invariants, and runtime verification flows. Agents use it to scope edits, run real end-to-end checks, and fuzz boundaries without guessing.

## Feature Index

| Feature ID | Name | Entrypoint (Route / CLI / Job) | Owning Modules | Primary Runtime Verification |
|---|---|---|---|---|
| `F-001` | `<feature name>` | `<route, CLI command, or entrypoint>` | `<src/features/...>` | `<command, Playwright spec, or CLI script>` |

---

## Feature Details

### `F-001`: `<Feature Name>`

- **Entrypoint / Route / CLI:** `<HTTP route, UI URL, CLI command, or event trigger>`
- **Owning Modules:**
  - `<path/to/entrypoint>`
  - `<path/to/core-logic>`
  - `<path/to/storage-or-adapter>`
- **Contracts & Invariants:**
  - `<external API contract, schema, or stored-data invariant>`
  - `<security, auth, or tenant-isolation boundary>`
- **Primary Runtime Verification Flow:**
  1. `<setup or seed step>`
  2. `<live user/CLI/API action>`
  3. `<asserted state, response, or UI outcome>`
- **Expected Artifacts:**
  - `<log, trace, JSON response, or screenshot path>`
- **Known Fuzz / Edge Inputs:**
  - `<boundary values, concurrency, invalid payloads, restart/recovery cases>`
