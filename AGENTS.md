# AGENTS.md

Guidance for AI coding agents working in this repository.

swift-liquid is an open-source Liquid template engine for Swift. **Read `ARCHITECTURE.md` before changing anything**: it is the design every change builds towards, and its *Rules for the code* section is what every review checks.

## Commands

```bash
swift build                                   # must finish with zero warnings
swift build --build-tests -Xswiftc -warnings-as-errors   # what CI runs: tests compile warning-free too
swift test                                    # all tests
swift test --filter <Suite or test>           # one suite
```

## Non-negotiable

- **No crash paths.** No `!`, `try!`, `as!`, `fatalError`, `precondition` or `unsafe*` in `Sources/`. The engine is built to run templates its host did not write, usually inside a long-running process; a crash ends that process.
- **No unbounded work.** Recursion checks a depth limit; loops count against `maxLoopIterations` and the render score; allocations sized by input are checked before they happen; arithmetic on input is checked.
- **No dependencies** in the `Liquid` target. Benchmarks and their dependencies live in `Benchmarks/`.
- **No application-specific concepts** in the library. It is a general engine: tags, filters and objects that belong to one application are registered by that application through the extension API.
- **Shopify compatibility is the default.** Any deliberate deviation is recorded in `Tests/ConformanceTests/Resources/skip-list.json` with its reason.

## Style

- Swift 6 language mode, strict concurrency, no warnings.
- Flat code: `guard` and early return, at most three levels of nesting, small single-purpose functions. A block that needs a comment to say what it does should be a function with that name.
- One type per file, named after the type.
- `///` documentation on every public declaration. Internal comments only for a non-obvious *why*.
- Tests: swift-testing only (`import Testing`, `@Suite`, `@Test`, `#expect`, `#require`). Write them with the code: normal behaviour, edge cases, failure modes, and a breach test for every limit a change touches.

## Documentation

- A change to public API updates, in the same pull request, its `///` documentation, the DocC article that covers it (`Sources/Liquid/Liquid.docc`) and the README.
- Every Swift sample in those places is compiled by a test in `Tests/DocumentationTests`, verbatim, with assertions on what it does. `SampleMirrorTests` fails when a sample has no copy there. Only a block that is not library code, such as the package manifest in the README, is exempt, marked `<!-- untested: reason -->`.
- A new area of the library gets an article of its own, listed in the *Topics* of `Liquid.md`. `scripts/docs --warnings-as-errors` must pass.

## Tests

Every change ships with its tests, in every layer it touches (ARCHITECTURE.md → *Testing*): unit tests per component, end-to-end tests through the public API only, conformance cases, and fuzz properties for anything that parses or allocates from input. Coverage must stay at or above **95 % of lines and 90 % of regions** in `Sources/` (`swift test --enable-code-coverage`); report the numbers for your change. A test asserts behaviour, not implementation: a refactor that keeps behaviour should not break one.
