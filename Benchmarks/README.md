# Benchmarks

Parse and render times and allocations of swift-liquid on realistic templates, a regression guard for CI, and a
comparison with the other Liquid engines for Swift.

This is a package of its own, so the library never gains a dependency: the root package's `swift build` and
`swift test` never see it. It uses [package-benchmark](https://github.com/ordo-one/benchmark), which measures wall
time, CPU time, instructions (macOS only; Linux needs perf events, which containers and CI runners do not give),
allocations and peak memory, and stores baselines and thresholds.

**Requirements:** Swift 6.3 or later (the library itself needs 6.0). On 6.3+ allocations are counted by
package-benchmark's own malloc interposer, so jemalloc is not needed. macOS 15 or Linux.

## Running

Always in release mode, which `swift package benchmark` uses:

```bash
scripts/benchmarks run                                  # every benchmark
scripts/benchmarks run --filter 'product-listing.*'     # one workload, parse and render (filters match whole names)
cd Benchmarks && swift package benchmark --help         # everything else package-benchmark can do
```

Each benchmark is named `<workload>.parse`, `<workload>.render` or `catalog-json.decode`. A run takes about a minute
and prints a table per benchmark: percentiles of each metric over up to 200 iterations or 2 seconds.

`swift test --package-path Benchmarks` checks that every workload renders what it is meant to, with every variable
it reads defined, so a misspelt path cannot quietly measure less work.

## Comparing a change

To compare your working copy with `main` (or any other git ref), on the same machine:

```bash
scripts/benchmarks compare                         # wall time against main
scripts/benchmarks compare my-branch~3 --filter 'nested-loops.*'
BENCHMARK_METRICS='wallClock instructions' scripts/benchmarks compare   # on macOS: instructions too
```

`compare` checks the ref out into a temporary worktree and runs **this checkout's** workloads against both versions
of the library, in turn, for three rounds (`BENCHMARK_ROUNDS`; `BENCHMARK_ROUNDS=1` for a quick look). It prints a
Markdown table with, for each benchmark and side, the least of its rounds' medians, and fails when a benchmark that
takes at least 1 ms is more than 25 % slower, or, when instructions are measured, when any benchmark executes more
than 2 % more of them; the message names the metric. [How time is compared](#how-time-is-compared) gives the
reasons. Instructions vary far less than time between runs, so on macOS they show a small change that time hides,
and they are the measure to use for a benchmark shorter than the floor.

For several experiments, named baselines are quicker:

```bash
cd Benchmarks
swift package --allow-writing-to-package-directory benchmark baseline update before
# … change the library …
swift package --allow-writing-to-package-directory benchmark baseline update after
swift package benchmark baseline compare before after
```

Every optimisation is backed by a benchmark here (ARCHITECTURE.md → *Rules for the code*): a pull request that
claims one shows the `compare` table, and records the new allocation counts if they changed.

## The regression guard in CI

`.github/workflows/benchmarks.yml` runs on every pull request, in release mode, in the `swift:6.4.3-noble` container,
pinned by the digest of its multi-platform index (the same digest as `CONTAINER` in `scripts/benchmarks`). Actions
are pinned by commit, as in `ci.yml`.

| Job | What it measures | Fails when | Why that threshold |
|---|---|---|---|
| **Allocations against the baseline** | The allocation count of every benchmark, against the counts stored in [`Thresholds/`](Thresholds) | any count moves by more than 1 %, up or down; or a benchmark has no stored count, or a stored count no benchmark | Allocation counts are the same on every run, and the same on x86-64 and arm64 Linux (`scripts/benchmarks check` passes against the same baseline on both, the x86-64 one emulated), so they are a hard gate that cannot flap. The 1 % absorbs the one allocation `JSONDecoder` sometimes adds to its 2.2 million. A count that drops fails too, so the baseline is tightened with the improvement and cannot let a later regression back in. |
| **Time against the base branch** | The wall time of every benchmark, for the pull request and for its base branch, measured in turn on the same runner with the pull request's workloads | a benchmark that takes at least 1 ms is more than 25 % slower | See below. |

The time job is skipped on pushes to `main`. Its job summary holds only the comparison table and, when it fails, the
metric that did. When the workloads do not build against the base branch, as when a pull request adds or changes the
API they use, it does not fail: it puts a warning at the top of the summary instead.

### How time is compared

A shared runner is not a quiet machine: other work takes its cores, and its speed drifts over minutes. Three rules
keep the time job from failing on that, without making it blind to a real slowdown.

- **Base and pull request take turns.** One round measures the base, then the pull request; there are three rounds.
  A runner that is slow for a minute is slow for both sides of a round, where measuring one whole side and then the
  other gives that minute to one of them.
- **The least median is compared.** Each round gives a benchmark's median over up to 200 iterations, which sets
  aside the iterations that were interrupted; the figure compared is the least of a side's three medians. What
  disturbs a measurement only ever adds time, never removes it, so the least disturbed round is the best estimate of
  what the code costs, where a mean or a single median carries the disturbance with it.
- **Only benchmarks of 1 ms or more are gated on time.** Parsing a short template takes 4 to 16 µs, so its 200
  iterations are over in about 3 ms: less than one scheduler time slice. A single interruption, or a core running at
  another frequency, then covers the whole measurement rather than a few of its iterations, and the median moves with
  it; at that scale the layout of the code in the binary can move it too. On CI those benchmarks showed slowdowns of
  20 % to 100 % for changes that measured within 2 % on a quiet machine. They are still measured and shown
  in the table, marked as not gated. A slower parser is caught by the two parse benchmarks above the floor,
  `output-heavy.parse` and `large-template.parse`, which run the same parser over hundreds of kilobytes, by the
  allocation gate, which covers every benchmark, and locally by comparing instructions, which has no floor.

The 25 % that remains is room for what the three rules do not remove. A smaller slowdown shows in the table.

The floor is `BENCHMARK_FLOOR_US` (microseconds, default 1000) and the number of rounds `BENCHMARK_ROUNDS`, for
`scripts/benchmarks compare` on any machine.

### Updating the baseline

When a change moves allocation counts on purpose, record the new counts and commit them with the change:

```bash
scripts/benchmarks update-baseline        # rewrites Benchmarks/Thresholds
scripts/benchmarks check                  # the CI check, locally
git add Benchmarks/Thresholds
```

Counts differ between platforms and Swift versions (Foundation on Linux is not Foundation on macOS), so both
commands run on Linux, in the CI container: on macOS they run it through Docker. Say in the pull request why a count
went up. When the CI container's Swift version changes, update the baseline in the same commit.

## Workloads

Every workload renders the same data: a collection of 1,000 products with 3–5 variants each, a user, a page, an
article, a menu and a settings object nested eight levels deep, built from a fixed seed
([`Catalog.swift`](Sources/LiquidWorkloads/Catalog.swift)) and decoded from JSON once, before measuring. Many of its
strings hold `&`, `<`, `>` and quotes, so escaping has work to do. Templates are in
[`Workloads.swift`](Sources/LiquidWorkloads/Workloads.swift) and the files beside it.

| Workload | What it stands for |
|---|---|
| `product-listing` | A collection page: 1,000 products with their variants, `if`/`unless`, `forloop`, a value read from outside the loop, and `escape`, `upcase`, `divided_by`, `round` and `join` |
| `nested-loops` | Four nested loops of 12, over arrays and ranges (20,736 innermost iterations), reading every loop variable and `forloop` |
| `output-heavy` | A long page of markup with HTML escaping on: 2,000 lines, each with three outputs whose text needs escaping |
| `layout-partials` | A layout that renders a header, a footer and 200 product cards from `render` partials with arguments, including `render … for`; partials are parsed once and cached, as a host does |
| `deep-lookups` | Eight-level object paths, array indexes, `first`, `last`, `size` and bracket lookups, for each of 1,000 products |
| `filters-string` | Chains of string filters: case, `replace`, `truncate`, `split`, `slice`, `append`, `url_encode` |
| `filters-math` | Integer and float arithmetic: `plus`, `times`, `divided_by` by integers and floats, `modulo`, `round`, `ceil`, `floor` |
| `filters-date` | `date` with several strftime formats, from date strings and Unix timestamps |
| `filters-html` | `escape`, `escape_once`, `strip_html`, `newline_to_br` and `url_encode` over product descriptions |
| `filters-array` | `join`, `sort`, `uniq`, `map`, `where`, `last` and `concat` over tags and variants |
| `large-template` | A 230 KB template of 160 sections that use most tags and filters; **parse only** |
| `catalog-json.decode` | The whole catalog (1.2 MB of JSON) decoded into `[String: LiquidValue]` with `JSONDecoder` |

`.parse` measures `Environment.parse` of the template and its partials; `.render` measures `Template.render` of the
parsed template. Every workload runs with the default `Environment`: strict syntax and HTML escaping on.

## Other engines

[`Comparison/`](Comparison) runs the same workloads on the other Liquid engines for Swift that are maintained,
licensed compatibly and build with a current toolchain on Linux and macOS. Each has a package of its own, so CI never
fetches them and their dependencies never meet:

```bash
cd Benchmarks/Comparison/ThorFuchs && ./fetch-engine        # once: clones tag 2.0.0 and checks its commit
swift run -c release ThorFuchsCheck                          # which workloads it runs, and whether its output matches
swift package benchmark                                      # the comparison
cd ../RhoePlatform && swift run -c release RhoeLiquidCheck && swift package benchmark
```

The RhoeLiquid package resolves about 30 packages (its server, command line and document dependencies), which is one
reason the comparison runs only locally, never in CI.

Each comparison runs this library next to the other engine, configured as the other engines behave: no automatic
escaping (the output-heavy page escapes each output with the `escape` filter instead). Only `parse` and `render` are
timed: each engine's environment, partial sources and escaped template are prepared once, before measuring. A render
is only compared when its output is byte for byte the same as this library's: each render benchmark's setup compares
the two and fails the benchmark with the first difference when they are not. The `…Check` executable prints the
same comparison for every workload.

| Engine | Version | Licence | Swift | What it cannot run |
|---|---|---|---|---|
| [Swift-Liquid](https://github.com/ThorFuchs/Swift-Liquid) by Thorsten Fuchs | 2.0.0 | Apache-2.0 | 6.4 | Nothing: every output is the same. Its package is also called `swift-liquid`, which SwiftPM cannot tell apart from this repository, so `./fetch-engine` clones it under another directory name and the package depends on it by path. Its module is also `Liquid`, so it is imported as `ThorFuchsLiquid`. |
| [RhoeLiquid](https://github.com/RhoePlatform/RhoeLiquid) | 0.1.1 | Apache-2.0 | 6.3 | `layout-partials`: it reads partials only from files, again on every render. Renders that fail their comparison: `product-listing` (it evaluates both sides of `and` and fails comparing nil with a number), `filters-string` (`capitalize` capitalizes every word), `filters-date` (`date` leaves out ` at %l:%M` of `%B %e, %Y at %l:%M %p`). Its render API is `async` and takes `[String: Any]`. |

### Results

Measured on 2026-12-11 on an Apple M4 (10 cores, 24 GB), macOS 27.2, Swift 6.4.3, release build, with the
library as released in 0.1.0. Each benchmark ran 2 warm-up iterations, then up to 200 iterations or 2 seconds, and each
comparison ran three times. Each cell is the least of the three median wall times per iteration, then the
allocations per iteration. The machine was shared with other work (1-minute load average between 3 and 9 during the
runs), which is why the least median is given: swift-liquid's three medians agree within 5 % for all but three
benchmarks. Allocation counts do not depend on load. swift-liquid's column is from the runs next to Swift-Liquid;
its runs next to RhoeLiquid agree within 5 %.

**Render**

| Workload | swift-liquid | Swift-Liquid (Fuchs) | RhoeLiquid |
|---|---|---|---|
| product-listing | 6.7 ms · 27K | 45 ms · 191K | fails |
| nested-loops | 9.7 ms · 23 | 72 ms · 271K | 50 ms · 110K |
| output-heavy | 4.2 ms · 14K | 32 ms · 109K | 83 ms · 420K |
| layout-partials | 1.2 ms · 4.9K | 15 ms · 114K | not run |
| deep-lookups | 1.4 ms · 16 | 29 ms · 153K | 6.8 ms · 38K |
| filters-string | 11 ms · 102K | 47 ms · 218K | output differs |
| filters-math | 4.3 ms · 34K | 24 ms · 117K | 5.4 ms · 21K |
| filters-date | 4.2 ms · 36K | 41 ms · 179K | output differs |
| filters-html | 6.9 ms · 36K | 50 ms · 248K | 85 ms · 476K |
| filters-array | 12 ms · 114K | 46 ms · 189K | 19 ms · 70K |

**Parse**

| Workload | swift-liquid | Swift-Liquid (Fuchs) | RhoeLiquid |
|---|---|---|---|
| product-listing | 12 µs · 98 | 35 µs · 330 | 40 µs · 707 |
| nested-loops | 5.1 µs · 36 | 15 µs · 123 | 12 µs · 121 |
| output-heavy | 1.9 ms · 14K | 6.9 ms · 92K | 8.6 ms · 166K |
| layout-partials | 15 µs · 134 | 41 µs · 381 | not run |
| deep-lookups | 6.0 µs · 41 | 18 µs · 219 | 21 µs · 390 |
| filters-string | 7.0 µs · 55 | 20 µs · 167 | 22 µs · 353 |
| filters-math | 7.3 µs · 55 | 22 µs · 204 | 22 µs · 352 |
| filters-date | 4.1 µs · 31 | 11 µs · 118 | 13 µs · 245 |
| filters-html | 4.1 µs · 29 | 11 µs · 110 | 13 µs · 228 |
| filters-array | 6.0 µs · 45 | 18 µs · 162 | 17 µs · 292 |
| large-template (230 KB) | 2.5 ms · 20K | 8.4 ms · 74K | 9.5 ms · 164K |

On these workloads swift-liquid renders 4 to 21 times faster than Swift-Liquid and 1.3 to 20 times faster than
RhoeLiquid where their outputs match, and parses about 3 times faster than either.

RhoeLiquid's `filters-math` render was faster than swift-liquid's until the profiling pass (issue #8): float
arithmetic read each float's digits by splitting text. It now reads them into an integer, and the render takes half
the time.

Not compared: [LiquidKit](https://github.com/brunophilipe/LiquidKit) (MIT), unmaintained since 2020 and with no Swift
package manifest. A 2022 copy of it adds a manifest but no licence and no changes since. No other Liquid engine for
Swift was found. Ruby Liquid is out of scope.
