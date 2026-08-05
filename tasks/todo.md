# TODO — Dictionary Search Performance

See `tasks/plan.md` for full detail, acceptance criteria, and measured baseline.

Build order matters. Each task is one commit. Do not start a phase until the
previous checkpoint is green.

## Phase 0: Green baseline (blocks everything else)

- [x] Task 0.1: Merge duplicate `start/2` in `application.ex` so the Sentry logger
      handler is actually installed. Do NOT supervise `Olam.SearchStats`.
      Covered by new `test/nila/application_test.exs`.
- [x] Task 0.1b: Moved `Olam.SearchStats` and its test to
      `tasks/archive/search_stats/` (not needed, per Q2). Archived not deleted,
      both files were untracked so git could not recover them.
- [x] Task 0.2: Deleted stale `test/dict_test.exs`
- [x] Task 0.3: Re-pointed `HomeLiveTest` at current markup, 7 tests
- [x] **CHECKPOINT A** — `mix test` reports 23 tests, 0 failures.

## Phase 1: Lock the contract

- [ ] Task 1.1: Characterization tests for `Olam.Dict.search/1` in
      `test/nila/dict_test.exs`, passing against the unmodified cache
- [ ] Task 1.2: Commit `bench/search_bench.exs` and `PERF.md` with the baseline
- [ ] **CHECKPOINT B** — contract executable, benchmark reproducible, suite green

## Phase 2: Free win

- [ ] Task 2.1: Delete both `IO.inspect` calls in `fast_dict_cache.ex`
      → expect cache load 1.32s to 0.29s, log it in `PERF.md`

## Phase 3: Rewrite

- [ ] Task 3.1: Rebuild `FastDictCache` on an `:ordered_set` keyed
      `{downcased_word, row_index}` with a bounded `:ets.next/2` prefix walk
      → expect typical queries 77ms to under 0.2ms, memory 160.6 MB to 55.2 MB
      → Phase 1 tests must pass unedited
- [ ] **CHECKPOINT C** — suite green, target numbers hit, `PERF.md` updated

## Phase 4: Amplifiers and latent bugs

- [x] ~~Task 4.1: Add `phx-debounce`~~ — dropped per Q3
- [ ] Task 4.2: Replace relative `priv/csv/enml` paths with
      `Application.app_dir/2` in `dict.ex` and `fast_dict_cache.ex`
- [ ] Task 4.4: Fix `aria-expanded` on the combobox. `home_live.html.heex:47` uses
      `aria-expanded={@meanings != []}`, which HEEx renders as a boolean attribute:
      omitted when false, `aria-expanded="aria-expanded"` when true. Neither is a
      valid ARIA value, so the expanded state is never announced. Fix is
      `aria-expanded={to_string(@meanings != [])}`. Found by the Phase 0 tests;
      held back because Phase 0 was meant to be behaviour-neutral.
- [ ] Task 4.3: Fix or delete `Olam.Dict.fallback_search` (runtime
      `NimbleCSV.define`, undefined `CSV.parse_stream/1`, wrong return shape)
- [ ] **CHECKPOINT D** — suite green, release built and smoke-tested

## Answered 2026-08-05

- Q1: Stale. "OLAM" is not relevant any more. Update the tests.
- Q2: `SearchStats` is not needed. Do not wire it up; take it out of the build.
- Q3: No debounce.
- Q4: Delete `fallback_search`.
