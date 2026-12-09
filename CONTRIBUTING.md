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
swift build -Xswiftc -warnings-as-errors      # no warnings
swift test                                    # everything passes
swift format lint --strict --recursive Sources Tests
scripts/coverage                              # line and region coverage of Sources/
scripts/docs --warnings-as-errors             # the documentation builds, every link resolves
```

CI runs the same steps on Linux (every supported Swift version) and macOS, plus the documentation build. A pull request that lowers coverage below the floor in ARCHITECTURE.md does not merge.

## Documentation

The documentation is tested like the code, so it cannot drift from it:

- A change to public API updates its `///` documentation, the DocC article that covers it in `Sources/Liquid/Liquid.docc`, and the README, in the same pull request.
- Every Swift sample in the README, the articles and the `///` comments has a verbatim copy in `Tests/DocumentationTests`, with assertions on its result. A test may put `#expect`, `#require` and `Issue.record` between a sample's lines; everything else must match. `SampleMirrorTests` fails on a sample without a copy.
- The articles describe only what exists. The README may show planned API in a block preceded by `<!-- untested: planned for 0.1, … -->`, and must say it is planned.

```bash
scripts/docs --warnings-as-errors             # build the DocC archive into .build/Liquid.doccarchive
```

Every CI run uploads the built documentation as the `documentation` artifact: download it, and serve the folder with any static file server (`python3 -m http.server`) to browse it at `/swift-liquid/documentation/liquid/`. A `pages` job in `ci.yml`, off until the repository is public, will publish the same archive to GitHub Pages.

## What a good pull request has

- **One change.** An unrelated fix gets its own pull request.
- **Tests in every layer it touches**: unit tests, an end-to-end test through the public API for anything a user can observe, a conformance case when it concerns Liquid behaviour, and a fuzz property when it parses or allocates from input.
- **A breach test for every limit it touches.**
- **No crash paths**: no `!`, `try!`, `as!`, `fatalError`, `precondition` or `unsafe` APIs in `Sources/`.
- **Documentation** (`///`) for every public declaration it adds or changes, the article and README updated, every sample mirrored in `Tests/DocumentationTests`, and a line in `CHANGELOG.md` under *Unreleased*.
- **Shopify compatibility.** If behaviour deliberately differs from Shopify Liquid, the pull request says why, and the case is added to the conformance skip list with that reason.

## Commit messages

Write what the change does in plain words ("Render tablerow with a limit of zero"). No conventional-commit prefixes. The pull request title becomes the squashed commit, so give it the same care.

## Code of conduct

This project follows the [Contributor Covenant](CODE_OF_CONDUCT.md).
