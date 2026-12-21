---
name: beautiful-html-templates
description: >-
  Builds polished, standalone HTML presentation slide decks from a curated
  local library of 34 design-forward templates (library/index.json and library/templates/).
  Use when the user asks to create, design, or build an HTML slide deck,
  presentation, pitch deck, keynote, or talk deck. Do not use for general
  web apps, marketing landing pages, or binary PPTX-only edits unless the
  goal is an HTML slide deck.
license: MIT
---

# Beautiful HTML Templates

Local library of 34 reusable HTML slide deck templates from `zarazhangrui/beautiful-html-templates`.

Read [`AGENTS.md`](./library/AGENTS.md) in full before starting any deck-building task — it is the complete operating manual for tone matching, adapting templates, extending missing layouts, and avoiding common pitfalls.

## Library Layout

The library is a git submodule in `library/`. Paths written inside `library/AGENTS.md` are relative to `library/`.

- [`AGENTS.md`](./library/AGENTS.md) — Complete operating manual and rules.
- [`index.json`](./library/index.json) — Compact metadata catalog for all 34 templates (`mood`, `tone`, `occasion`, `formality`, `density`, `scheme`, `best_for`, `avoid_for`, `slide_count`). Read this first instead of scanning every template folder.
- `library/templates/<slug>/` — Self-contained template folders (`template.html`, `design.md`, `template.json`, and `deck-stage.js` when used).
- [`runtime/deck-stage.js`](./library/runtime/deck-stage.js) — Shared `<deck-stage>` web component runtime.
- `library/screenshots/` — Reference slide captures (3 slides per template) if you need to inspect visuals directly.

## Mandatory 6-Step Workflow

Follow the full sequence in [`AGENTS.md`](./library/AGENTS.md); do not skip Step 1 or Step 4:

1. **Ask occasion and mood first** — Ask the user for (1) the occasion and (2) the desired mood/vibe before reading template HTML or picking a style.
2. **Shortlist 3 distinct candidates from [`index.json`](./library/index.json)** — Match on `mood`, `tone`, and `best_for` first (treat `avoid_for` as a soft warning; sanity-check `formality`, `density`, and `scheme`). Choose 3 meaningfully different directions.
3. **Build 3 real title-slide previews** — Read each candidate's `library/templates/<slug>/template.html`, take slide 1 only, populate it with the user's real title/topic/subtitle/author/date, and save self-contained HTML previews (e.g. `previews/01-<slug>.html`) along with any required sibling assets (`deck-stage.js`, CSS).
4. **Open all 3 previews and wait for selection** — Open every preview in the user's browser and send clickable absolute file paths; wait for the user to choose one.
5. **Clone and adapt the chosen template** — Copy the chosen `library/templates/<slug>/` folder into the user's target workspace:
   - **Preserve** fonts/imports, `:root` palette, layout grid, slide-level CSS classes, decorative elements/SVGs, and navigation runtime.
   - **Replace** all placeholder headlines, body copy, stats, dates, chrome tokens (`[Topic]`, `[Year]`), and image placeholders.
   - **Scale slides** by duplicating existing layouts or dropping unused slides, updating page numbers (`NN / TT`).
   - **Extend missing layouts** inside the chosen template's exact design system (consult `library/templates/<slug>/design.md`). Never mash layouts from two different templates.
6. **Open the finished deck and report the path** — Open the final HTML deck in the browser and send the clickable absolute path with a one-line tone-match rationale and any caveats.

## OS Note for Opening Previews & Decks

[`AGENTS.md`](./library/AGENTS.md) references macOS `open <path>`. Use the platform command:

- **Linux:** `xdg-open /absolute/path/to/file.html`
- **macOS:** `open /absolute/path/to/file.html`

Always include the clickable absolute file path in your reply as well.

## Updating the Template Library

`library/` is a git submodule of `https://github.com/zarazhangrui/beautiful-html-templates`. To pull upstream template updates later:

```bash
git -C ~/.claude/skills submodule update --remote beautiful-html-templates/library
```
