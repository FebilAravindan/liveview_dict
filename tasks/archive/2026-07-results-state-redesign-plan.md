# Implementation Plan: Results State Redesign (Pencil `n1ikf2` — "Home — Results")

## Overview

Implement the approved results-state design in the homepage LiveView: a compact
masthead while searching, the active query in a bordered field with an x-clear
button, and results as an open, book-like list below the field — serif headwords
with human-readable part-of-speech labels, meanings joined on one Malayalam line,
divider-separated entries. Search behavior, events, ARIA contracts, hooks, and
SEO surfaces stay intact. Builds on the token/font foundation from the kXuuN pass.

## Design contract (node `n1ikf2`)

- **Masthead (results state):** wordmark 40px serif brand (vs 60 empty), subtitle
  14px, no tagline. Empty state keeps the kXuuN masthead.
- **Search field:** same 56px bordered surface; search icon turns `brand` when a
  query is active; an 18px x-clear icon on the right.
- **Results:** open list (no card/dropdown chrome) in the 600px column below the
  field. Each entry = row of [headword — Source Serif 4, 22px, ink] +
  [POS — Inter 13 italic secondary, e.g. "noun"], then meanings joined with
  " · " in Noto Serif Malayalam 24px / 1.35 line-height, ink. Entries separated
  by 1px `line` dividers with 22px vertical padding.

**Accepted deviations (flag at review):**
1. Copy-meaning button is kept per entry (existing feature; not in mock) as a
   quiet icon aligned with the entry header.
2. The listbox/combobox ARIA structure and ids (`#searchbox__results_list`,
   `data-word`, `show-meaning`) are preserved — visual placement changes, the
   semantic contract does not (hook + tests depend on it).
3. One dictionary row per (headword, POS) group: the design shows "love · noun"
   and "love · verb" as separate entries, so `meanings_list` is grouped by
   `part_of_speech` at render time. Pure presentation — `Olam.Dict` untouched.

## Architecture decisions

- **POS mapping is a pure template helper** (`{n}`→noun, `{a}`→adjective,
  `{v}`→verb, `{adv}`→adverb, `{conj}`→conjunction, `{prep}`→preposition,
  `{pron}`→pronoun, `{interj}`→interjection, `{idm}`→idiom, `{phrv}`→phrasal
  verb, `{phr}`→phrase, `{abbr}`→abbreviation, `{propn}`→proper noun; `{-}`/`{}`
  → hidden). Unknown values fall back to the braces-stripped raw string.
- **Source Serif 4** joins the existing Google Fonts link; Tailwind gets
  `font-serif-display`.
- **State-conditional masthead** via `@meanings != []` classes — no new assigns.

## Task list

### Phase 1: Foundation
- [ ] **Task 1 — Source Serif 4 + helpers** (S)
  - Font link + `font-serif-display` family; `pos_label/1` and
    `group_by_pos/1` helpers in `OlamWeb.HomeLive` with unit coverage via
    LiveView rendering tests.
  - Verify: `mix assets.build` clean; `mix test` green.

### Phase 2: The results state
- [ ] **Task 2 — Field + masthead state switch** (S)
  - Query text/x-clear in the field (x fires existing `clear_search`); compact
    masthead classes when results shown; tagline shown on empty state only.
  - Acceptance: Escape and x both clear; empty state unchanged vs kXuuN build.
  - Verify: LiveView tests; browser: type → clear via x.
- [ ] **Task 3 — Open results list** (M)
  - Results move below the field as the open dividered list with new row
    anatomy (serif headword + POS + joined ML meanings + quiet copy button).
    Keep `ul#searchbox__results_list[role=listbox]`, per-row `.link` with
    `data-word`/`phx-click="show-meaning"`, copy hook ids.
  - Acceptance: all 31+ tests green without weakening; AA contrast; long
    entries (6 meanings) wrap cleanly at 375px.
  - Verify: `mix test`; browser screenshots (desktop + fallback) vs mock.

### Checkpoint (complete)
- [ ] `mix format` + full suite green; visual parity with `n1ikf2`; SEO
  surfaces unchanged (meta/JSON-LD/sr-only diff).

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Moving the list breaks SearchBar arrow-key nav | Med | Keep `#searchbox__results_list a` selector chain intact; manual keyboard pass |
| POS grouping changes test-visible row counts | Med | Tests select by `data-word`/aria, not row counts; run suite per task |
| 24px ML meanings overflow on mobile | Low | `fixed-width` wrap + responsive size step-down (text-xl on mobile) |
| `{-}`/`{}` POS renders noise | Low | Helper hides empty/unknown-dash labels |

## Open questions
- None blocking; deviations 1–3 need sign-off at review.
