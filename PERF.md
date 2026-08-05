# Performance ledger

Every optimization attempt on dictionary search, kept and reverted alike, so a
dead idea stays dead and nobody re-runs it next quarter.

Reproduce any number here with:

```
mix run bench/search_bench.exs
```

Latency figures are medians of 5 runs. Compare against run-to-run variance before
calling anything an improvement; the spread on this machine is roughly ±8ms at the
baseline and well under 0.05ms after Phase 3.

---

## Baseline (2026-08-05, before any change)

OTP 28, Elixir 1.19.0-rc.0, `priv/csv/enml` at 192,309 rows and 11 MB.

```
objects   576,927        (3 inserts per row: :exact, :index, :prefix)
memory    160.6 MB
type      bag

a          94.34 ms      absolute   84.21 ms
ab         79.04 ms      z          84.14 ms
abs        78.15 ms      the        79.24 ms
abso       78.11 ms      run        85.39 ms
absolut    71.41 ms      tiger      76.84 ms
```

Latency is flat across prefix lengths. That is the diagnosis: `:ets.select` with a
`binary_part` guard on the key cannot use the key, so every call walks all 576,927
objects. The `:bag` type has no ordering to exploit either.

Cache load, measured separately during investigation:

```
3x insert per row, with IO.inspect     1.32 s
3x insert per row, no IO.inspect       0.29 s
1x insert into ordered_set             0.09 s
```

---

## Attempts

| Idea | Baseline → Result | Verdict | Why |
|---|---|---|---|
| Remove `IO.inspect` from the cache (Phase 2) | app boot 1.79s → 1.03s | **kept** | 192,309 lines printed at boot, one per row, plus one line per search. Boot saving is 0.76s here and larger in production, where output goes to journald rather than a pipe. Search latency unmoved, as expected. |
| `bag` with 3 keys per row → single `ordered_set` with a bounded prefix walk (Phase 3) | typical query 78ms → 0.2ms; worst case 94ms → 16ms; memory 160.6MB → 55.2MB; app boot 1.03s → 0.81s | **kept** | Well outside the ±8ms baseline variance. All 12 characterization tests passed unedited, so the contract held. |

### Phase 3 detail

```
query      before      after
a          94.34 ms   16.23 ms
ab         79.04 ms    0.85 ms
abs        78.15 ms    0.24 ms
abso       78.11 ms    0.09 ms
absolut    71.41 ms    0.07 ms
absolute   84.21 ms    0.06 ms
z          84.14 ms    0.23 ms
the        79.24 ms    1.63 ms
run        85.39 ms    0.21 ms
tiger      76.84 ms    0.04 ms

objects    576,927    192,309
memory     160.6 MB    55.2 MB
type       bag        ordered_set
app boot   1.03 s      0.81 s
```

Single-letter queries stay the slowest because they match tens of thousands of
rows, and every match is collected before ranking. 16ms is inside budget, so the
500-candidate cap stays declined.

---

## Ideas considered and not taken

**Cap prefix candidates at 500 before fuzzy ranking.** Prototyped. Cuts the
single-letter query from 15.79ms to 0.54ms, and leaves every other query
unchanged since they match far fewer than 500 rows. Not taken: it changes which
candidates reach the fuzzy ranker, so results for one and two character queries
would differ from today. `test/nila/dict_test.exs` pins that ranking. 15.79ms
worst case is inside budget without it. Revisit only if single-letter queries
become a measured problem.

**Debounce the search input.** `home_live.html.heex:49` uses `phx-change` with no
`phx-debounce`, so every keystroke triggers a search. Declined 2026-08-05: it is a
behaviour change users feel, and the per-query cost after Phase 3 is low enough
that it is not needed for performance reasons.
