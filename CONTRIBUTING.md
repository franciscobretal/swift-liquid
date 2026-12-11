# Contributing to swift-liquid

Thank you for helping. This engine renders templates written by untrusted people, so the bar for a change is: it is correct, it is bounded, it is tested, and it reads clearly.

## Before you start

- For anything bigger than a small fix, open an issue first so we can agree on the approach.
- Read [ARCHITECTURE.md](ARCHITECTURE.md). Its *Rules for the code* and *Testing* sections are what every review checks.
- Security problems (a crash, a limit that can be bypassed, a way to read data a template should not see) are reported privately: see [SECURITY.md](SECURITY.md).

## Setup

You need Swift 6.0 or later (Linux or macOS). There are no dependencies.

```bash
swift build
swift test
```

## Before you open a pull request

```bash
swift build --build-tests -Xswiftc -warnings-as-errors   # no warnings, in the library or its tests
swift test                                               # everything passes
swift format lint --strict --recursive Sources Tests Fuzz
swift test --enable-code-coverage                        # then:
scripts/coverage --min-lines 95 --min-regions 90         # line and region coverage of Sources/
scripts/docs --warnings-as-errors                        # the documentation builds, every link resolves
```

CI runs the same steps on Linux (every supported Swift version) and macOS, and the whole suite under the address, thread and undefined-behaviour sanitizers. A pull request that lowers coverage below 95 % of lines or 90 % of regions does not merge.

Two more packages live beside the library, so that it never gains a dependency. You need them only when a change touches what they measure:

```bash
swift test --package-path Benchmarks          # the benchmark workloads render what they are meant to
scripts/benchmarks compare                    # time against main; see Benchmarks/README.md
scripts/benchmarks check                      # allocation counts against the stored baseline (runs in Docker on macOS)
swift build --package-path Fuzz               # the fuzz harnesses build
scripts/fuzz parser 60                        # fuzz one target for a minute (Docker on macOS); see SECURITY.md
```

## The rules

These are what every review checks. [ARCHITECTURE.md](ARCHITECTURE.md) gives the reasons.

- **Nothing can crash.** No `!`, `try!`, `as!`, `fatalError`, `precondition` or `unsafe` APIs in `Sources/`. The engine runs templates its host did not write, usually in a long-running process, and a crash ends that process.
- **Nothing is unbounded.** Recursion checks a depth limit, loops count against `maxLoopIterations` and the render score, an allocation sized by input is checked before it happens, and arithmetic on input is checked.
- **No dependencies** in the `Liquid` target. Benchmarks and fuzzing have packages of their own.
- **Nothing that belongs to one application.** The library is a general engine. A tag, filter or object that only one application needs is registered by that application through the extension API, and examples use neutral objects: `product`, `article`, `blog`, `page`, `user`, `collection`.
- **Shopify compatibility is the default.** A deliberate difference is recorded in `Tests/ConformanceTests/Resources/skip-list.json` with its reason.
- **Flat, small code.** Swift 6 language mode, strict concurrency, no warnings; `guard` and early return, at most three levels of nesting, one type per file, `///` on every public declaration, and comments only for a *why* that is not obvious.
- **Tests with swift-testing** (`import Testing`), written with the code.

## Documentation

The documentation is tested like the code, so it cannot drift from it:

- A change to public API updates its `///` documentation, the DocC article that covers it in `Sources/Liquid/Liquid.docc`, and the README, in the same pull request.
- Every Swift sample in the README, the articles and the `///` comments has a verbatim copy in `Tests/DocumentationTests`, with assertions on its result. A test may put `#expect`, `#require` and `Issue.record` between a sample's lines; everything else must match. `SampleMirrorTests` fails on a sample without a copy.
- The documentation describes only what exists. A block that is not library code, such as the package manifest in the README, is preceded by `<!-- untested: reason -->`; nothing else is exempt.

```bash
scripts/docs --warnings-as-errors             # build the DocC archive into .build/Liquid.doccarchive
```

Every CI run uploads the built documentation as the `documentation` artifact, so a pull request's documentation can be read before it merges: download it, unpack the tarball into a folder named `swift-liquid`, serve that folder's parent with any static file server (`python3 -m http.server`), and browse `/swift-liquid/documentation/liquid/`. On every push to `main`, the `pages` job in `ci.yml` publishes the same archive to <https://franciscobretal.com/swift-liquid/documentation/liquid/>.

## What a good pull request has

- **One change.** An unrelated fix gets its own pull request.
- **Tests in every layer it touches**: unit tests, an end-to-end test through the public API for anything a user can observe, a conformance case when it concerns Liquid behaviour, and a fuzz property when it parses or allocates from input.
- **A breach test for every limit it touches.**
- **No crash paths**: no `!`, `try!`, `as!`, `fatalError`, `precondition` or `unsafe` APIs in `Sources/`.
- **Documentation** (`///`) for every public declaration it adds or changes, the article and README updated, every sample mirrored in `Tests/DocumentationTests`, and a line in `CHANGELOG.md` under *Unreleased*.
- **Shopify compatibility.** If behaviour deliberately differs from Shopify Liquid, the pull request says why, and the case is added to the conformance skip list with that reason.

## Commit messages

Write what the change does in plain words ("Render tablerow with a limit of zero"). No conventional-commit prefixes. The pull request title becomes the squashed commit, so give it the same care.

## Releasing

For maintainers. A release is a tag on `main`; the `Release` workflow does the rest.

1. Move the entries under *Unreleased* in `CHANGELOG.md` to a new `## [x.y.z] - YYYY-MM-DD` section, leave *Unreleased* empty above it, and update the link references at the bottom of the file. Merge that through a pull request.
2. Tag the merged commit and push the tag: `git tag -a vx.y.z -m "swift-liquid x.y.z" && git push origin vx.y.z`.
3. The workflow builds and tests the tagged commit, then creates the GitHub release with that version's changelog section as its notes. The Swift Package Index picks the tag up by itself.

## Code of conduct

This project follows the [Contributor Covenant](CODE_OF_CONDUCT.md).
