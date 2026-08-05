# Implementation Plan: Dictionary Search Performance

## Overview

Dictionary search currently costs 67 to 92 milliseconds per call and the cost does
not vary with the query. Replace the full-table scan in `Olam.FastDictCache` with a
bounded prefix walk over an `:ordered_set`, and remove debug output that runs on
every search and on every row at boot.

The measured target is under 0.2ms for typical queries, a 0.09s cache load instead
of 1.32s, and 55.2 MB of ETS instead of 160.6 MB.

Built test-first. Every task follows red, green, refactor, and every performance
task carries a before and after number measured the same way.

---

## Baseline (measured 2026-08-05, this machine, `priv/csv/enml`, 192,309 rows)

```
search_prefix("a")          91.7 ms      cache load     1.32 s
search_prefix("abs")        76.5 ms      ETS objects  576,927
search_prefix("absolut")    70.8 ms      ETS memory   160.6 MB
search_prefix("absolute")   66.9 ms
search_prefix("the")        77.6 ms      suite      25 tests, 11 failures
search_prefix("run")        77.4 ms
```

Medians of 5 runs each.

## Root cause

`lib/nila/fast_dict_cache.ex:22` calls `:ets.select` with a match spec whose only
filter is a `binary_part` guard on the key variable. ETS cannot use the key for
that, so it walks all 576,927 objects on every call. The table is a `:bag`, which
has no ordering to exploit. Flat latency across prefix lengths is the confirmation.

Two amplifiers:

- `home_live.html.heex:49` uses `phx-change` with no `phx-debounce`, so every
  keystroke triggers a full scan.
- Each row is inserted three times, under `:exact`, `:index`, and `:prefix` keys,
  which is what makes the table large enough for the scan to hurt.

## Target design

One `:ordered_set` keyed by `{downcased_word, row_index}`, one copy per row. Prefix
search starts at `{prefix, -1}`, walks forward with `:ets.next/2`, and stops at the
first key whose word no longer starts with the prefix.

Uncapped, not capped at 500 candidates. Capping is faster for single-letter queries
(0.54ms vs 15.79ms) but changes which candidates reach the fuzzy ranker, so results
for one and two letter queries would differ from today. 15.79ms worst case is well
inside budget and keeps behaviour identical.

---

## The contract that must not change

`Olam.Dict.search/1` takes `%{"query" => binary}` and returns a list of
`{english_entry, [entry]}` tuples, at most 5, where each entry is a map with
`:english_entry`, `:part_of_speech`, and `:malayalam_definition`.

`home_live.html.heex:100` destructures exactly that shape, and
`index.ex:35` pattern matches `[{english_word, meanings_list} | _]` for SEO. This
contract is currently unwritten and untested. Phase 1 exists to write it down as
executable tests before anything is touched.

---

## Phase 0: Green baseline

TDD needs a green suite. There are 11 failures right now and none of them relate to
performance. Each has a different cause and a different fix.

### Task 0.1: Supervise `Olam.SearchStats`, and repair the duplicate `start/2`

`lib/nila/application.ex` defines `start/2` twice, at line 9 and line 39. Both
clauses match any argument, so the first wins and lines 39 to 44 are dead. Two
consequences: `Olam.SearchStats` is never started, and the Sentry logger handler
added in commit `02d7913` is never installed.

- **Files:** `lib/nila/application.ex`
- **Change:** merge the two clauses into one, add `Olam.SearchStats` to `children`,
  keep the `:logger.add_handler` call inside the surviving clause.
- **Acceptance:** the 4 `Olam.SearchStatsTest` tests pass. `mix compile` no longer
  warns about grouped clauses. `Process.whereis(Olam.SearchStats)` is a live pid at
  runtime.
- **Verify:** `mix test test/nila/search_stats_test.exs` and
  `mix compile --force 2>&1 | grep application.ex` returns nothing.

### Task 0.2: Retire the stale `test/dict_test.exs`

The file calls `Olam.Dict.search(".net")` with a bare string against a function that
only accepts a map, and asserts a missing word returns `"tiger"`. It is abandoned
scaffolding that has never passed.

- **Files:** `test/dict_test.exs`
- **Change:** delete it. Phase 1 replaces it with real contract tests at
  `test/nila/dict_test.exs`.
- **Acceptance:** 2 failures gone, no coverage lost, because it asserted nothing true.
- **Verify:** `mix test`

### Task 0.3: Update `HomeLiveTest` to the current markup

Five tests assert on markup that the completed results-state redesign replaced
(see `tasks/archive/2026-07-results-state-redesign-plan.md`). They look for a
`p` containing `"OLAM"`, a `button` and `label` reading `"Search"`, and
`#dict-search`.

- **Files:** `test/live/home_live_test.exs`
- **Change:** re-point each assertion at the current DOM. Assert on the stable
  contract, not styling: `#search-input` exists, `role="search"` form exists, the
  results region appears once a query returns entries.
- **Acceptance:** 5 failures gone, and each test still asserts something that
  would break if the search UI regressed.
- **Verify:** `mix test test/live/home_live_test.exs`

### CHECKPOINT A

`mix test` reports 23 tests, 0 failures. Stop and review before touching
performance code. Nothing in Phase 0 has changed application behaviour except
starting a GenServer that was always meant to be started.

---

## Phase 1: Lock the contract before changing it

### Task 1.1: Characterization tests for `Olam.Dict.search/1`

These describe what the code does today. They must pass against the current
implementation, unchanged. They are the net that makes Phase 3 safe.

- **Files:** new `test/nila/dict_test.exs`
- **Tests (write red first by asserting, then confirm they pass as written):**
  - `%{"query" => ""}` returns `[]`
  - a known word returns a non-empty list
  - every element is a `{binary, list}` tuple
  - every entry map has all three keys, non-nil
  - at most 5 tuples returned
  - `"ABSOLUTE"` and `"absolute"` return the same result (case insensitivity)
  - an exact-match query puts that headword in the results
  - a query with no prefix matches returns `[]`
- **Acceptance:** all pass against unmodified `fast_dict_cache.ex`. If one fails,
  the current behaviour is not what we assumed, and that finding gets recorded
  before proceeding.
- **Verify:** `mix test test/nila/dict_test.exs`

### Task 1.2: Commit the benchmark as a script

The verify step of every later task needs the same command as the baseline, or
the comparison is meaningless.

- **Files:** new `bench/search_bench.exs`, new `PERF.md`
- **Change:** the script measures cache load, ETS object count, ETS memory, and
  median-of-5 latency for a fixed query list. `PERF.md` records the baseline table
  above and has an empty ledger for attempts.
- **Acceptance:** `mix run bench/search_bench.exs` reproduces the baseline numbers
  within run-to-run variance.
- **Verify:** run it twice, confirm the spread is small enough to distinguish a
  real change from noise.

### CHECKPOINT B

Contract is executable, benchmark is repeatable, suite is green. This is the point
of no regret: everything after here can be reverted cleanly.

---

## Phase 2: The free win

### Task 2.1: Remove `IO.inspect` from the cache

`fast_dict_cache.ex:86` prints once per row at boot, 192,309 lines. Line 20 prints
on every search. In production both go to journald.

- **Files:** `lib/nila/fast_dict_cache.ex`
- **Change:** delete both `IO.inspect` calls. Nothing else.
- **Acceptance:** Phase 1 tests still pass. Cache load drops measurably.
- **Verify:** `mix run bench/search_bench.exs`, record before and after in
  `PERF.md`. Expected around 1.32s to 0.29s on load. Search latency should barely
  move, and if it does not, that is fine, the win here is boot time and log volume.
- **Commit** separately so the number is attributable.

---

## Phase 3: The rewrite

### Task 3.1: Rebuild `FastDictCache` on an `:ordered_set`

One vertical slice: index shape, prefix walk, and the public functions that use
them, all in one change, because the storage shape and the read path cannot be
changed independently.

- **Files:** `lib/nila/fast_dict_cache.ex`
- **Change:**
  - table becomes `:ordered_set`, `read_concurrency: true`, keyed
    `{downcased_word, row_index}`, one insert per row
  - `search_prefix/2` walks forward from `{prefix, -1}` via `:ets.next/2`, stops
    when the word stops matching, then groups, fuzzy-filters, and takes 5 exactly
    as today
  - `get_exact/1` becomes a bounded walk over `{word, _}` keys rather than an
    `:exact` key lookup
  - `search_fuzzy/2` either walks the whole table or is deleted if unused
  - honour the `limit` argument, which both functions currently ignore
    (`search_prefix` takes `limit \\ 20` then hardcodes `Enum.take(5)`)
- **Acceptance:** every Phase 1 test passes with no edit. Full suite green.
- **Verify:** `mix run bench/search_bench.exs`. Target: typical queries under
  0.2ms, `"a"` under 16ms, load under 0.1s, memory near 55 MB. Record in `PERF.md`.
- **Revert rule:** if the improvement does not clear run-to-run variance, revert
  and log it. Given the measured prototype this is not the likely outcome, but the
  rule holds.

### CHECKPOINT C

Full suite green, benchmark shows the target numbers, `PERF.md` has both entries.
Review before the remaining fixes.

---

## Phase 4: Amplifiers and latent bugs

Separate tasks because they are separate risks, and one of them changes behaviour
users can feel.

### Task 4.1: Debounce the search input

- **Files:** `lib/nila_web/live/home_live/home_live.html.heex`
- **Change:** add `phx-debounce="150"` to the search input at line 66.
- **Acceptance:** typing sends roughly one event per pause, not one per keystroke.
  `HomeLiveTest` still passes, since `render_change` bypasses client debouncing.
- **Note:** this is a felt behaviour change. 150ms is a starting point, not a
  measured optimum. Worth confirming in a browser before it lands.

### Task 4.2: Fix the `priv` paths

`dict.ex:29` and `fast_dict_cache.ex:71` both use the relative path
`"priv/csv/enml"`, which depends on the working directory and does not resolve
inside a release. This is a production correctness bug, not a performance one.

- **Change:** `Application.app_dir(:nila, "priv/csv/enml")` in both places.
- **Acceptance:** suite green. Verified against a built release, not just `mix run`.
- **Verify:** `MIX_ENV=prod mix release` then start it and search.

### Task 4.3: Repair the fallback path in `Olam.Dict`

Three problems in one small function. `dict.ex:27` calls `NimbleCSV.define` inside
the function body, so it defines a module at runtime on every call. The compiler
already warns that `CSV.parse_stream/1` is undefined. And `fallback_search`
returns a list of maps, while the template and the SEO code both expect
`{word, entries}` tuples, so if this path ever ran it would crash the render.

- **Change:** move the `NimbleCSV.define` to module level, and either fix the
  return shape to match the contract or delete the fallback. Deleting is defensible:
  the cache is supervised and starts before the endpoint, so `:cache_not_ready`
  should not be reachable.
- **Acceptance:** a test that exercises the fallback shape, or a documented
  decision to remove it. Compiler warning gone.

### CHECKPOINT D

Full suite green. Release built and smoke-tested. `PERF.md` complete.

---

## Open questions

These need your answer. Phases 1 through 3 do not depend on them.

1. **Task 0.3** rewrites five test assertions to match current markup. I read those
   tests as stale relative to the completed redesign, not as real regressions. If
   any of "OLAM", a Search button, a Search label, or `#dict-search` is supposed to
   still be in the DOM, then it is a genuine regression and the fix belongs in the
   template instead.
2. **Task 0.1** wires up `Olam.SearchStats`, which is untracked work in progress.
   If it was deliberately left unsupervised, say so and I will skip those 4 tests
   in Phase 0 instead.
3. **Task 4.1** debounce at 150ms is a guess. Happy to leave it out entirely.
4. **Task 4.3** deleting the fallback versus fixing it.

## Out of scope

Hackney 4.x migration, the `earmark` retirement, the `ADMIN_USER` systemd
configuration, and the 11 to 0 test count change are all tracked elsewhere.
