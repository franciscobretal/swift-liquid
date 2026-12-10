# Security policy

swift-liquid is designed to render templates written by untrusted people. A way to break that promise is a security vulnerability, and is treated as one.

## What counts

- A template or data that **crashes** the process (a trap, a stack overflow, an out-of-memory).
- A template that **exceeds a limit without the limit stopping it**: unbounded time, memory, output, recursion or loop iterations.
- A template that **reads or writes something it should not**: data outside the values the host passed in, the file system, the network, or another render's state.
- **Escaping** that can be bypassed when HTML escaping is on.

## How it is checked

The documentation's *Security* article states the threat model: what a template cannot do, and what stays the host's responsibility (its own tags, filters, drops and partial sources; the values it passes in; where the output is used). The render score bounds a render's work in proportion to what it does, and the default deadline of 5 seconds is the backstop.

- **Fuzzing.** `Fuzz/` holds coverage-guided libFuzzer harnesses for the parser in each syntax mode, parse and render with hostile data, partials and custom tags and blocks, the JSON reader, analysis that follows partials, and every standard filter, with the default limits (a tenth of the render score) for one input in eight and tight ones otherwise. Each checks invariants beyond not crashing: CPU time within what the render score allows, output and assignments within their limits, raised limits never changing a finished render, the same result twice, the syntax modes agreeing, and escaped output never holding `<`, `>`, `"`, `'` or a bare `&` from the data. The Security article lists what they do not check. Run one with `scripts/fuzz <parser|render|json|analysis|filters> [seconds]` (Docker on macOS); CI runs each briefly on every pull request and for 30 minutes nightly.
- **Regressions.** Every finding is fixed with a regression test in `Tests/`, and its minimised input is kept in `Fuzz/Corpus/<target>`, which `swift test --package-path Fuzz` replays.
- **Sanitizers and torture tests.** The suite runs under the address and undefined-behaviour sanitizers in CI, and under the thread sanitizer except for the suites that time renders; `Tests/LiquidTests/Limits` breaches every limit, at its default and with templates built to multiply work, within a fixed time.

A reproduction from `scripts/fuzz` is a good report: include the input file and the target.

## Reporting

Report privately through GitHub: open the repository's **Security** tab and choose **Report a vulnerability**. Do not open a public issue or pull request.

Include the template, the data, the configuration (`Environment` and limits), the Swift version and platform, and what happened. A minimal reproduction helps most.

You will get an acknowledgement within 7 days. Once a fix is ready, it is released with an advisory that credits you, unless you prefer otherwise.

## Supported versions

Before 1.0, only the latest release receives security fixes.
