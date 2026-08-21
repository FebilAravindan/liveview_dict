# Nila — Product & Frontend Spec

> Living specification for **Nila (നിള)**, a free English → Malayalam dictionary web app.
> This spec is **frontend/UI-focused**: it anchors the LiveView interface, design
> system, and acceptance criteria for ongoing UI work (e.g. `/impeccable`), while
> recording enough of the whole-app context to keep changes safe.

---

## 1. Objective

**What it is:** A fast, free, open-source English→Malayalam dictionary web app built
with Phoenix LiveView, aimed at Kerala students, professionals, and Malayalam learners
worldwide.

**Core promise:** Type an English word, instantly see accurate Malayalam meanings — on
mobile or desktop, with no signup, no ads, no friction.

**Primary users**
- Students in Kerala looking up word meanings quickly.
- Malayalam learners (diaspora, non-native) needing English→Malayalam translation.
- Professionals who want a clean, reliable reference.

**Frontend goal for current work:** Elevate the existing single-page search UI into a
polished, distinctive, accessible interface — sharper visual hierarchy, confident
typography (Latin + Malayalam script), thoughtful empty/loading/error states, and
delightful-but-quiet micro-interactions — **without regressing SEO, routes, or search
performance**.

---

## 2. Commands

Elixir / Phoenix standard workflow (see `README.md`, `mix.exs`).

| Task | Command |
|------|---------|
| Install & set up deps + assets | `mix setup` |
| Run dev server | `mix phx.server` (or `iex -S mix phx.server`) |
| Run tests | `mix test` |
| Run a single test file | `mix test test/live/home_live_test.exs` |
| Format code | `mix format` |
| Build/watch CSS | `tailwind` (via esbuild/tailwind deps, dev only) |
| Build/watch JS | `esbuild` (dev only) |

Local app runs at http://localhost:4000.

**Deploy (production — do not run casually):**
`sudo systemctl restart nila`; logs via `sudo journalctl -u nila -f`.

---

## 3. Project Structure

Phoenix 1.7 / LiveView 1.0 app. Note the OTP app is `:nila` but modules are namespaced
`Olam*` / `OlamWeb*` (legacy name — keep consistent, do not rename).

```
lib/
  nila.ex, nila_web.ex          # app + web entrypoints
  nila/
    dict.ex                     # core dictionary search (Olam.Dict.search/1)
    fast_dict_cache.ex          # in-memory cache for fast lookups
    suggestions.ex              # user-submitted word suggestions
    repo.ex, mailer.ex, application.ex
  nila_web/
    router.ex, endpoint.ex, telemetry.ex, gettext.ex
    seo_helpers.ex              # page titles, meta descriptions, JSON-LD
    sentry_live_view_hook.ex    # error reporting
    components/
      core_components.ex        # shared HEEx components
      layouts.ex, layouts/*.heex
    live/home_live/
      index.ex                  # HomeLive — the main search LiveView
      meaning_list.ex
      home_live.html.heex       # PRIMARY UI TEMPLATE
    controllers/                # suggestions, admin, SEO, page, errors
test/                           # mirrors lib/ (dict, suggestions, live, controllers)
assets/                         # JS hooks (SearchBar) + CSS/Tailwind
priv/, config/                  # data, static, environment config
```

**Key UI surface:** `lib/nila_web/live/home_live/` (`index.ex` + `home_live.html.heex`)
is where nearly all user-facing interaction lives. The `SearchBar` JS hook drives the
combobox behavior.

---

## 4. Code Style

- **Formatting:** `mix format` is authoritative (`.formatter.exs`). Run before finishing.
- **Elixir:** idiomatic pipelines; LiveView state via `assign/3`; keep `mount` →
  `handle_event` → template flow readable. Follow existing patterns in `index.ex`.
- **Templates:** HEEx with Tailwind utility classes (current convention). Keep Malayalam
  text in `font-malayalam`. Preserve existing ARIA attributes and `sr-only` SEO content.
- **Naming:** keep the `Olam`/`OlamWeb` module namespace; files under `nila*` paths.
- **CSS:** Tailwind-first. Introduce shared component classes or tokens rather than
  copy-pasting long utility strings when the same pattern repeats.
- **Accessibility is part of style, not optional:** roles (`combobox`, `listbox`,
  `search`), `aria-*`, keyboard handling (Escape, arrow keys), and focus states must be
  preserved and improved, never dropped.

---

## 5. Testing Strategy

- **Framework:** ExUnit. `DataCase` / `ConnCase` in `test/support/`.
- **Coverage today:** `dict_test.exs`, `suggestions_test.exs`, LiveView test
  (`test/live/home_live_test.exs`), controller tests (suggestions, admin, errors).
- **Rule (boundary):** `mix test` must pass — keep all existing tests green before
  declaring work done.
- **For UI changes:** exercise the LiveView test (search flow, results rendering,
  empty state). Add/extend `home_live_test.exs` assertions when behavior changes
  (e.g. new states, changed markup that tests rely on).
- **Manual verification for visual work:** run `mix phx.server`, drive the real search
  flow (type a word → see meanings → clear → empty state) on mobile + desktop widths.

---

## 6. Boundaries

**Always**
- Run `mix format` and `mix test`; keep tests green before finishing.
- Preserve accessibility (ARIA roles/labels, keyboard nav, focus, `sr-only` content).
- Match existing conventions (Tailwind utilities, `Olam*` namespace, HEEx patterns).

**Ask first**
- **Adding or upgrading any dependency** (Elixir in `mix.exs`/`mix.lock`, or JS/asset
  deps) — confirm before pulling anything new.
- Structural refactors that move or rename modules/files.
- Changes that alter LiveView event contracts consumed by JS hooks.

**Never (without explicit confirmation)**
- Modify **dictionary data files, DB migrations, seeds, or `Olam.Dict` search
  semantics** — the data and lookup behavior are the product's core.
- Touch **production/deploy config**: `config/runtime.exs` prod paths, `.env.production`,
  `setup_ec2.sh`, systemd units, or anything under deployment.
- Change **public URLs/routes, meta tags, canonical URLs, or structured data (JSON-LD)**
  in `seo_helpers.ex` / templates — SEO is a hard constraint. Visual redesign must keep
  the same crawlable content, headings semantics, and metadata.

---

---

## 7. Feature Spec — Search Insights & Quick Actions

> Added 2026-07-09. Three user-selected features. Design constraint carried from
> PRODUCT.md: no accounts, no ads, nothing competes with the search box.

### Assumptions (correct these before implementation)

1. **There is no live database.** `Olam.Repo` config is commented out, no migrations
   exist, and suggestions persist to a JSONL file. Therefore "periodic DB persist"
   for search counts is implemented as **ETS + periodic flush to a DETS file**
   (OTP built-in, zero new deps, mirrors the `:suggestions_file` pattern).
2. A "committed search" — the only thing that increments counters or recent-search
   history — is: (a) the user selects a result from the combobox, or (b) a page
   loads with a `?q=` param that returns ≥1 result. Per-keystroke
   `get_suggestions` events are **never** counted.
3. Counted words are the resolved dictionary headword, normalized lowercase —
   not the raw keystrokes.
4. No per-user tracking of any kind: no IPs, no session IDs, aggregate counts only.
   Recent searches never leave the browser.

### 7.1 Most Searched Words ("Trending")

**What:** The homepage empty state shows a quiet "Trending searches" list — the top 8
most-searched headwords as tappable chips. Tapping one runs that search
(`push_patch` to `?q=word`, reusing the existing route — no new URLs, no SEO change).

**How:**
- New `Olam.SearchStats` GenServer owning a public ETS table.
  `record(headword)` via `:ets.update_counter/4` (never blocks the search path);
  `top(n)` reads sorted counts.
- Flush ETS → DETS file every 5 minutes and in `terminate/2` (trap exits).
  Path configurable as `:nila, :search_stats_file` (like `:suggestions_file`).
  On boot, hydrate ETS from DETS so counts survive restarts/deploys.
- LiveView: `HomeLive.mount` assigns `:trending` (only when no active query);
  new `handle_event("select_result", ...)` (or the existing selection path) calls
  `Olam.SearchStats.record/1`.

**Acceptance criteria:**
- Trending section renders only on the empty state, only when ≥3 words have counts
  (cold start shows nothing — no placeholder clutter).
- Typing keystrokes does not increment any counter (test: drive `get_suggestions`
  N times, counts unchanged).
- Counts survive an app restart (test: flush, restart GenServer, `top/1` intact).
- Search latency unchanged: recording is a cast/counter, never a call on the hot path.

### 7.2 Recent Searches (local, private)

**What:** Under the search box on the empty state, the user's own last 8 committed
lookups as chips, with a "clear" affordance. Stored in `localStorage`
(`nila:recent-searches`) only — never sent to the server.

**How:**
- Extend the existing `SearchBar` JS hook (or a sibling `RecentSearches` hook in
  `assets/js/`): on a committed search, prepend to the localStorage list (dedupe,
  cap 8); on mount, render chips client-side; chip click populates the input and
  triggers the search; "Clear" empties the key.
- Server renders only an empty container — content is purely client-side, so SEO
  markup and crawlable content are untouched.

**Acceptance criteria:**
- Nothing renders for a first-time visitor (no empty shell visible).
- Chips appear after a committed search, most recent first, no duplicates, max 8.
- Clear removes the list and the localStorage key.
- Keyboard accessible (chips are buttons, focus visible); list has an `aria-label`.

### 7.3 Copy / Share a Meaning

**What:** Each result row gets a quiet copy action (and share on supporting devices):
copies `word — മലയാളം meaning · https://niladict.in?q=word` to the clipboard;
`navigator.share` is used when available, otherwise copy-link fallback.

**How:**
- Small JS hook using the async Clipboard API; share URL is the existing canonical
  `?q=` URL (no new routes).
- Transient "Copied" confirmation (~1.5 s), announced via an `aria-live="polite"`
  region; icon-only button has an `aria-label` and ≥44 px tap target on mobile.

**Acceptance criteria:**
- Copied text contains the headword, the Malayalam meaning, and the share URL.
- Feedback is visible and screen-reader announced; honors `prefers-reduced-motion`.
- The action is visually quiet — it must not compete with the meanings themselves.

### Files expected to change

```
lib/nila/search_stats.ex            (new — GenServer + ETS/DETS)
lib/nila/application.ex             (supervise SearchStats)
lib/nila_web/live/home_live/index.ex        (trending assign, committed-search event)
lib/nila_web/live/home_live/home_live.html.heex  (trending, recent, copy UI)
assets/js/*                         (RecentSearches + CopyMeaning hooks)
config/config.exs                   (:search_stats_file)
test/nila/search_stats_test.exs     (new)
test/live/home_live_test.exs        (extended)
```

### Success criteria (feature pass is "done" when)

- `mix format` clean, `mix test` fully green including new tests.
- All three features work keyboard-only and on a 375 px viewport.
- No change to routes, meta tags, canonical URLs, JSON-LD, or crawlable content.
- Empty state still reads calm: trending + recent are subordinate to the search box.

### Open questions

- Should trending decay over time (e.g. weekly reset) so it doesn't fossilize?
  Default: no decay in v1; revisit if the list goes stale.

---

_Confirm this spec, then proceed to `/impeccable craft` for the UI implementation pass._

---

## 8. Feature Spec — Learning Words (curated word packs)

> Added 2026-07-12. User-selected scope: **curated word packs** on a **new `/learn`
> route**, learner progress in **localStorage only**. Explicitly out of scope for v1:
> flashcards, quiz mode, save-from-search, accounts/sync.

### Assumptions (correct these before implementation)

1. **Packs are hand-curated, static data** — an Elixir module or `priv/` JSON file
   listing pack metadata (slug, title EN+ML, description, ordered headwords).
   Words resolve to meanings at runtime via `Olam.FastDictCache.get_exact/1`;
   no changes to dictionary data or search semantics.
2. **"Progress" means marking a word as learned** inside a pack (checkbox/toggle),
   stored per-browser in `localStorage` (`nila:learn:<pack-slug>`), never sent to
   the server. This is the lightweight use of the chosen persistence; no spaced
   repetition in v1.
3. **New public routes are in scope** (`/learn`, `/learn/:slug`) — this deliberately
   relaxes the "never change public URLs" boundary for *additive* routes only;
   existing URLs, meta tags, and JSON-LD remain untouched. New pages get their own
   titles/meta via `SeoHelpers` conventions and are added to the sitemap.
4. Entry point: one quiet "Learn" link on the homepage (must not compete with the
   search box), plus direct URL access (packs are crawlable, SEO-friendly content).

### 8.1 Screens

**A. Pack index — `/learn`**
- Header states purpose in one line (dual script, e.g. "Learn Malayalam words" +
  "വാക്കുകൾ പഠിക്കാം").
- Each pack: title, one-line description, word count, and (client-side) the user's
  progress (e.g. "12 of 50 learned") rendered by a JS hook so server HTML stays
  user-agnostic and cacheable.
- 4–6 launch packs curated from the dataset, e.g. Everyday words, Home & family,
  Food, School, Travel, Nature. Server-rendered, crawlable.

**B. Pack detail — `/learn/:slug`**
- Ordered word list: English headword + Malayalam meaning(s) set in `font-malayalam`
  with generous line-height (conjuncts are dense).
- Per-word "learned" toggle (client-side, localStorage); pack progress summary at top.
- Each word links to its dictionary entry (`/?q=word`) for the full lookup.
- Reuses the copy-meaning affordance from section 7.3 where it fits.
- Unknown slug → friendly 404 back to `/learn`.

**C. States**
- First visit: progress at zero — the page must read as content, not as an empty
  dashboard (no "nothing here" framing; the words ARE the content).
- All learned: quiet completion note, link to another pack. No confetti — calm brand.
- localStorage unavailable: toggles hidden or inert; list still fully readable.

### 8.2 Architecture sketch

```
lib/nila/word_packs.ex            (new — static pack data + lookup, resolves via FastDictCache)
lib/nila_web/live/learn_live/     (new — index.ex, show.ex + templates)
lib/nila_web/router.ex            (add live "/learn", live "/learn/:slug")
lib/nila_web/seo_helpers.ex       (titles/meta for learn pages; sitemap entries — additive only)
assets/js/hooks/learn_progress.ts (new — localStorage learned-toggles + progress)
test/nila/word_packs_test.exs     (new)
test/live/learn_live_test.exs     (new)
```

### 8.3 Acceptance criteria

- `/learn` and `/learn/:slug` render server-side with full word content (SEO-crawlable);
  progress UI is purely client-side enhancement.
- Every pack word resolves to at least one Malayalam meaning at test time (no dead
  entries — guarded by `word_packs_test.exs`).
- Toggling "learned" persists across reloads in the same browser; nothing is sent
  to the server (assert no new LiveView events carry progress data).
- Keyboard-only usable; toggles are real buttons/checkboxes with visible focus and
  accessible names; WCAG AA contrast; `prefers-reduced-motion` honored.
- Existing routes, meta tags, canonical URLs, JSON-LD unchanged; `mix test` green.

### 8.4 Boundaries delta (for this feature only)

- **Always:** keep learn pages fast and light (no new JS deps); dual-script typography
  quality equal to the search page.
- **Ask first:** adding packs that require editing dictionary data; any new dependency;
  changing the homepage beyond one "Learn" link.
- **Never:** track progress server-side; alter `Olam.Dict` search; touch existing SEO
  surfaces beyond additive sitemap/title entries.

### Open questions

- Pack size target (30–60 words each?) and which 4–6 packs ship first — needs a
  curation pass over the dataset.
- Should pack detail paginate/group long lists (e.g. groups of 10) — decide during
  `/impeccable shape`.

---

## 9. Feature Spec — Home Redesign + Browse (A–Z) Screen

> Added 2026-07-13. Design-first: this section is the contract for a **Pencil design
> pass** in `nila-dict.pen`. No production code changes are authorized by this section
> — implementation is a separate, later decision (see Phasing).

### 9.0 Why

The production home screen (captured as node `WxyrK` in `nila-dict.pen`) has **no visual
hierarchy**. Everything — wordmark, subtitle, search field, chips, results — sits at a
similar weight and a similar grey, so nothing tells the eye what matters. The Malayalam
meaning is the product, and it is currently rendered as a caption to the English
headword rather than as the thing you came for.

**The single design goal:** make the Malayalam meaning the loudest element on the page,
and give every other element a defensible rank beneath it.

### 9.1 Assumptions (correct these before designing)

1. **The palette is locked.** `tailwind.config.js:22-32` already carries the design
   tokens and cites `nila-dict.pen` as their source. The redesign changes **structure
   and typography only** — it introduces no new colours:
   `brand #17573A` · `page #F6F7F5` · `surface #FFFFFF` · `ink #1A241E` ·
   `soft #566056` · `hint #6B746B` · `line #E4E8E3` · `chipbg #EEF1EC`.
2. **The search field and the suggestion form stay `surface` (#FFFFFF) on `page`
   (#F6F7F5).** This card-on-paper contrast is a carried constraint, not a variable.
3. **`Olam.Dict` cannot list words.** It exposes only `search/1` (prefix + fuzzy
   fallback, `dict.ex:10-23`). A Browse/A–Z screen needs a **new** read API over
   `FastDictCache` (e.g. `list_by_letter/2`, paginated). Adding a new function is not
   the same as changing search semantics — but §6 puts `Olam.Dict` behind a "never
   without confirmation" gate, so **this needs explicit sign-off before any code.**
   The design pass does not require it; it can proceed against representative data.
4. Fonts are **Manjari** (Malayalam) + **IBM Plex Sans / IBM Plex Mono** (Latin, UI,
   micro-labels), already applied to the Pencil token set. Production still loads
   Noto + Inter + Source Serif 4 and is **out of sync by design** until ported.

### 9.2 Screens

**A. Home — redesigned (empty + results states)**

Hierarchy contract, loudest to quietest:

| Rank | Element | Treatment |
|---|---|---|
| 1 | Malayalam meaning | Largest type on the page; `ink`; Manjari. The only thing at display size. |
| 2 | English headword | Clearly subordinate — smaller, `soft` or `ink` at lower weight. It is the *key*, not the *answer*. |
| 3 | Search field | `surface` card, always reachable, but it recedes once results exist. |
| 4 | Part of speech, counts, labels | `hint`, IBM Plex Mono micro-caps. Metadata, never content. |
| 5 | Chrome — wordmark, footer, ODbL | `hint`. Present, ignorable. |

Everything currently on the home screen must survive: wordmark നിള + both subtitles,
live search with clear button, results grouped by part of speech, per-row copy button,
recent searches (localStorage, private), trending chips with the
`love/water/book/friend` fallback, ODbL footer, and a route to the suggestion form.

**B. Browse — A–Z index (new screen)**

The dictionary currently has exactly one way in: you must already know the word you
want. Browse is the second door.

- A–Z letter navigation; selecting a letter lists headwords under it.
- Each row: English headword + its primary Malayalam meaning (hierarchy contract
  above still applies — the Malayalam carries the weight).
- Rows link into the word's meaning; the search field remains present.
- Must degrade to a real, crawlable link graph — this is the SEO argument for the
  screen, and it replaces what the `sr-only` block in `home_live.html.heex:23-42` is
  currently faking.

### 9.3 Acceptance criteria (design pass is "done" when)

- Home renders both the empty and results states, and in the results state the
  Malayalam meaning is unambiguously the largest, highest-contrast element.
- Every function listed in 9.2.A has a visible home in the new design. Nothing from
  production is silently dropped.
- Search field and suggestion form are `#FFFFFF` on `#F6F7F5`.
- No colour outside the eight locked tokens appears anywhere.
- Browse renders with letter navigation and a populated word list.
- Every screen passes a Pencil `snapshot_layout(problemsOnly: true)` with no findings.

### 9.4 Boundaries delta (this feature only)

- **Always:** keep the eight locked colours; keep search + suggestion on white;
  preserve every existing home-screen capability.
- **Ask first:** adding `Olam.Dict.list_by_letter/2` or any new dictionary read API
  (per Assumption 3); adding a `/browse` route; porting the Pencil design into
  `home_live.html.heex`.
- **Never:** introduce new colours; change `Olam.Dict.search/1` semantics; alter
  existing routes, canonical URLs, or JSON-LD; ship the design to production as part
  of the design pass.

### 9.5 Phasing

1. **Design in Pencil** (this spec authorizes only this). New Home + Browse frames in
   `nila-dict.pen`.
2. **Review** — you look at the frames and redirect.
3. **Implementation spec** — only after the design is agreed, and only after the
   `Olam.Dict` read-API question in Assumption 3 is answered.

### Open questions

- Browse: paginate long letters (e.g. "S" will be huge) or lazy-load? Decide during
  the design pass.
- Does Browse replace the trending chips on Home, or coexist with them?
- Is Browse a top-level route (`/browse`) or a per-letter route (`/browse/:letter`)?
  Routing is an SEO decision under §6's hard constraint — deferred to implementation.

---

_Next: Pencil design pass on Home + Browse against §9. No production code until §9.5
step 3._

---

## 10. Feature Spec — Word Detail Page (`/word/:word`)

Source design: Pencil node `KEWU6`, frame **"Desktop — Word — Love"**, in
`/home/febil/Documents/pencil/nila-dict.pen`.

### 10.0 Why

`PRODUCT.md` names SEO as a primary success measure: "learners find specific word
pages via search engines". Today there are no word pages. The app has exactly one
user-facing route, `live "/", HomeLive`. Every meaning is behind a live search
interaction, which a crawler never performs. This feature adds the page that search
engines can actually index, and gives users a stable URL to share.

### 10.1 Data reality (verified, not assumed)

The whole dictionary is one file: `priv/csv/enml`. Tab separated with quote escaping,
parsed by `Olam.DictCSV` (NimbleCSV). **192,310 rows, 59,041 distinct headwords.**

| Column | Example | Meaning |
|---|---|---|
| `from_content` | `Love` | English headword. Not unique; repeats once per meaning. Capitalised in the file. |
| `types` | `{n}` | Part-of-speech code. 18 distinct values. |
| `to_content` | `സ്നേഹം` | One Malayalam gloss. **One row is one gloss.** |

Part-of-speech distribution across all rows:

```
{n} 91582   {a} 40277   {v} 39262   {-} 16056   {adv} 2722
{idm} 600   {conj} 498  {phrv} 396  {prep} 235  {pron} 167
{phr} 119   {interj} 107 {abbr} 96  {propn} 79  {} 54
{pfx} 32    {auxv} 19   {sfx} 8
```

At runtime this lives in `Olam.FastDictCache`: a named ETS `ordered_set` keyed by
`{downcased_headword, row_index}`, values shaped

```elixir
%{english_entry: "Love", part_of_speech: "{n}", malayalam_definition: "സ്നേഹം"}
```

The row index keeps duplicate headwords unique and preserves file order. Because the
table is ordered, all rows for one headword are contiguous, and so are all headwords
sharing a prefix. Both lookups this feature needs are therefore cheap walks, not scans.

**The mock's numbers check out against the file.** `Love` has 25 rows: 18 `{n}` and
7 `{v}`. The design shows "25 meanings", noun count 18, verb count 7.

### 10.2 Design-to-data mapping

| Design element (node) | Source | Status |
|---|---|---|
| Headword "Love" (`QhWTe`) | `from_content` | Direct |
| Sense group heads നാമം/NOUN, ക്രിയ/VERB (`loLnl`, `tziRO`, `MKEEY`, `wqkGZ`) | `types` code via a static label map | Needs the map in 10.4 |
| Gloss chips (`c8lah`, `lhneO`) | `to_content`, one row per chip | Direct |
| Counts 25 / 18 / 7 (`fu3Je`, `Nbs9U`, `oTfO4`) | Row counts | Direct |
| "In this entry" sidebar (`nTKiM`) | Same row counts | Direct, minus the usage-note line |
| Related Words Loved / Lover / Lovely / Lovers (`QlGZT`) | Prefix walk on the ETS index. All four verified present: 2, 7, 8, 2 rows | Direct |
| Breadcrumb, query in top bar (`BAlIR`, `euQu7`) | Route param | Direct |
| Attribution (`tW6d4`) | Static string | Direct |
| **Usage Note (`XHgY1`)** | **No such field.** The mock's note text `ചില കളികളിൽ സ്കോർ ഒന്നും കിട്ടാത്ത അവസ്ഥ` is CSV row 89732, an ordinary `{n}` gloss the designer promoted | **Cut. See 10.3** |
| **Save button (`RVUvx`)** | No accounts, no client persistence | **Cut. See 10.3** |
| Share button (`U3DjNB`) | Client-side only | Keep |

Two known defects in the mock, recorded so nobody re-derives them:

1. It shows 18 noun chips **and** a usage note, but the data has 18 nouns total
   including the note row. The counts and the chips cannot both be right.
2. Chip `അനുരാഗം` does not exist as a noun gloss for `Love`. In the data
   `അനുരാഗം` appears only inside the verb phrase `അനുരാഗം ജനിക്കുക`.

### 10.3 Resolved decisions

These were open and are now settled. Do not revisit without saying why.

- **Usage Note: cut from v1.** Every gloss renders as a chip, long ones included.
  The alternative was a length heuristic, which would fire on 11,983 rows (6.2% of
  the file) and misclassify legitimate multi-word glosses like `വാത്സല്യം കാട്ടുക`.
  Revisit only if a curated notes source appears.
- **Gloss order: shortest gloss first**, measured in graphemes, ties broken by file
  order. The data carries no sense ranking, and raw file order puts `കൊതി` ahead of
  `സ്നേഹം` for `Love`, which reads as arbitrary to a Malayalam reader. Shortest-first
  is not linguistically principled but it surfaces single-word direct equivalents
  ahead of descriptive phrases.
- **Save: cut. Share: kept.** A Save button implies a durable list users expect to
  survive a device change, which conflicts with the no-signup promise in `PRODUCT.md`.
- **URL: `/word/:word`.** Namespaced to avoid collisions. The 59,041 headwords
  include `about`, `admin`, and `robots`, so a bare `/:word` is unsafe.
- **Render: LiveView.** Reuses `HomeLive`'s `SearchBar` hook so the top bar searches
  without a page load. First render is full HTML, so it stays crawlable.
- **Sitemap: unchanged in this feature.** Word pages stay reachable through internal
  Related Words links. Indexing strategy for 59,041 URLs is a separate decision.

### 10.4 Capability map

Five modules. M1, M2, M3 are independent and can land in any order. M4 needs all
three. M5 needs M4.

| id | Module | Depends on | Deliverable |
|---|---|---|---|
| M1 | `dict-word-lookup` | — | `Olam.Dict.get_word/1` |
| M2 | `dict-related-words` | — | `Olam.Dict.related/2` |
| M3 | `pos-labels` | — | POS code to `{Malayalam, English}` label map |
| M4 | `word-page` | M1, M2, M3 | Route, `OlamWeb.WordLive`, template |
| M5 | `word-page-seo` | M4 | Title, description, canonical, JSON-LD |

Build order: **M1 → M2 → M3 → M4 → M5**, or M1/M2/M3 in parallel then M4, M5.

#### M1 — `Olam.Dict.get_word/1`

`Olam.FastDictCache.get_exact/1` returns a *single* entry and is not usable here.
Add a sibling that walks every key for one headword.

```elixir
@spec get_word(String.t()) :: {:ok, map()} | :not_found

# {:ok, %{
#   headword: "Love",              # from_content as written in the file
#   total: 25,
#   senses: [
#     %{code: "{n}", label_ml: "നാമം", label_en: "NOUN", count: 18,
#       glosses: ["ഇച്ഛ", "കൊതി", "രതി", ...]},
#     %{code: "{v}", label_ml: "ക്രിയ", label_en: "VERB", count: 7,
#       glosses: [...]}
#   ]
# }}
```

- Walk the ordered set forward from `{downcased, -1}`, stop at the first key whose
  headword is not an exact match. Same shape as the existing `walk_prefix/1`, with
  equality instead of `starts_with?`.
- `headword` is the `english_entry` of the first row, so display casing comes from
  the file rather than from the URL.
- Group by `part_of_speech`. Sense order: fixed precedence `{n} {v} {a} {adv}` first,
  everything else after, each tier by descending count.
- Gloss order: ascending `String.length/1` (graphemes), stable within equal lengths.
- Returns `:not_found` for an unknown headword. Returns `:not_found`, never a crash,
  when the ETS table does not exist yet, matching `search_prefix/2`'s
  `{:error, :cache_not_ready}` handling in `Olam.Dict.search/1`.

#### M2 — `Olam.Dict.related/2`

```elixir
@spec related(String.t(), pos_integer()) :: [String.t()]
```

- Prefix walk on the same index, reusing the existing `walk_prefix/1` path.
- Exclude the headword itself. Deduplicate by headword; return display casing.
- Order by ascending headword length, then alphabetically. Take `limit` (default 4,
  matching the design's four sidebar rows).
- Returns `[]` for words with no prefix siblings. **The sidebar section must hide
  entirely when the list is empty**, not render an empty box.

#### M3 — POS labels

A static map from code to `{Malayalam label, English label}`, covering all 18 codes
listed in 10.1 plus `{}` and `{-}`. Unknown or blank codes fall back to a neutral
label rather than rendering `{-}` to the user.

#### M4 — Word page

- `live "/word/:word", WordLive` in the `:browser` scope of `router.ex`.
- `mount/3` downcases the param, calls `get_word/1` and `related/2`.
- `:not_found` renders a 404 through the existing `OlamWeb.ErrorHTML` path. It must
  return HTTP 404, not a 200 with an empty page, or the SEO work in M5 is undone.
- Template ports `KEWU6` section by section: top bar with the existing `SearchBar`
  hook, breadcrumb, headword row with counts, one block per sense, related-words
  sidebar, "In this entry" sidebar, footer attribution.

#### M5 — SEO

`OlamWeb.SeoHelpers` already has `dictionary_entry_json_ld/2` and
`word_meta_description/2`, both taking a flat list of entry maps. Reuse them by
passing the ungrouped row list. Add a canonical URL for `/word/:word`.

### 10.5 Acceptance criteria

- `GET /word/love` returns 200 and renders 25 glosses: 18 under നാമം/NOUN and 7 under
  ക്രിയ/VERB.
- The counts rendered in the headword row and the "In this entry" sidebar are computed
  from the rows, and agree with each other.
- Within the noun block, `സ്നേഹം` (5 graphemes) renders ahead of
  `ചില കളികളിൽ സ്കോർ ഒന്നും കിട്ടാത്ത അവസ്ഥ`.
- The Related Words sidebar on `/word/love` shows Loved, Lover, Lovers, Lovely, each
  linking to its own `/word/:word`.
- A word with no prefix siblings renders without an empty Related Words box.
- `GET /word/notarealword` returns HTTP 404.
- Casing is insensitive in the URL and correct in the display: `/word/LOVE`,
  `/word/love`, and `/word/Love` all render the headword as `Love`.
- Malayalam text uses `font-malayalam`. Both scripts stay legible at body size per
  §6 and `PRODUCT.md`.
- No Save button ships. Share ships and is keyboard reachable.
- The page carries a canonical URL, a word-specific `<title>` and meta description,
  and valid `DefinedTerm` JSON-LD.
- `mix test` passes with no regressions. `mix format` is clean.

### 10.6 Testing strategy

- `test/nila/dict_test.exs` extends to cover `get_word/1`: known word grouping and
  counts, gloss ordering, sense ordering, `:not_found`, case insensitivity, and
  display casing taken from the file.
- New assertions for `related/2`: known siblings, self-exclusion, limit, and the
  empty case.
- New `test/live/word_live_test.exs`: renders a known word, asserts both sense blocks
  and the counts, asserts related links resolve, asserts 404 on an unknown word.
- Manual pass per §5: `mix phx.server`, visit `/word/love` at mobile and desktop
  widths, tab through the page, confirm focus states and Share.

### 10.7 Boundaries delta (this feature only)

- **Always:** keep the `Olam` / `OlamWeb` module namespace; keep Malayalam in
  `font-malayalam`; preserve ARIA roles and keyboard handling on the reused search
  bar; keep the eight locked colours from §9.
- **Ask first:** changing `priv/csv/enml` or its schema; adding a sitemap entry for
  word pages; adding any persistence layer; changing `Olam.FastDictCache`'s table
  key shape.
- **Never:** change `Olam.Dict.search/1` semantics (§6); alter existing routes or
  canonical URLs; ship a 200 response for an unknown word; invent glosses that are
  not in the data.

### 10.8 Built (2026-08-21)

All five modules landed. 84 tests pass, 24 on the dictionary reads and 25 on the page.

| Module | Lands in |
|---|---|
| M1 | `Olam.Dict.get_word/1`, `Olam.FastDictCache.get_all/1` |
| M2 | `Olam.Dict.related/2`, `Olam.FastDictCache.prefix_headwords/1` |
| M3 | `Olam.PartOfSpeech` |
| M4 | `OlamWeb.WordLive`, `lib/nila_web/live/word_live/word_live.html.heex`, `OlamWeb.WordNotFoundError`, one router line |
| M5 | `assign_seo_data/2` in `OlamWeb.WordLive`, reusing `OlamWeb.SeoHelpers` |

Also: the eight locked colours from §9.1 were added to `assets/tailwind.config.js`,
which previously carried only the Phoenix scaffold's `brand: "#FD4F00"`. §9.1 asserts
those tokens were already there; they were not. `brand` now resolves to `#17573A`,
which changes the version badge in `app.html.heex` from orange to green. Nothing else
referenced the old value. A `ShareWord` JS hook was added and wired into `app.js`.

Two things the spec did not anticipate, both now covered by tests:

- **Multi-word headwords work.** `/word/tiger%20mom` resolves. Verified routes encode
  the space and Phoenix decodes the param, so no special handling was needed. This
  closes the open question below rather than deferring it.
- **Pluralisation.** The count chip said "1 meanings" for single-row headwords.

**Home results now link to word pages.** `home_live.html.heex:102` fired
`phx-click="show-meaning"`, an event `OlamWeb.HomeLive` never handled, so clicking a
search result crashed the LiveView. Each row is now `<.link navigate={word_path(...)}>`.
That fixes the crash and gives crawlers a real href into every word page, which is the
internal link graph §10.3 relied on in place of a sitemap. Three tests in
`home_live_test.exs` cover it: the href, the click redirect, and the encoded
multi-word case.

**Ordering did less than hoped.** Shortest-first is a real improvement on file order,
but on `/word/love` it still leads with `കൊതി`, `മോഹം`, `രതി`, `ഇച്ഛ` and puts `സ്നേഹം`
fifth. Gloss length is a proxy for directness, and a weak one. The mock's editorial
order is not reachable from this data. Getting it needs the curated rank column that
§10.3 deferred.

### Open questions

- Sense precedence beyond `{n} {v} {a} {adv}`: is descending count the right tiebreak,
  or should the full 18-code order be fixed explicitly?
- Does the Related Words sidebar want prefix siblings only, or also words that
  *contain* the headword? Prefix-only is what the index makes cheap.
- Mobile rendering of the word page was not visually verified. The layout collapses to
  one column below `md`, but the browser window would not resize below ~1250px on the
  verification machine.
