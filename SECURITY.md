# Security policy

swift-liquid is designed to render templates written by untrusted people. A way to break that promise is a security vulnerability, and is treated as one.

## What counts

- A template or data that **crashes** the process (a trap, a stack overflow, an out-of-memory).
- A template that **exceeds a limit without the limit stopping it**: unbounded time, memory, output, recursion or loop iterations.
- A template that **reads or writes something it should not**: data outside the values the host passed in, the file system, the network, or another render's state.
- **Escaping** that can be bypassed when HTML escaping is on.

## Reporting

Report privately through GitHub: open the repository's **Security** tab and choose **Report a vulnerability**. Do not open a public issue or pull request.

Include the template, the data, the configuration (`Environment` and limits), the Swift version and platform, and what happened. A minimal reproduction helps most.

You will get an acknowledgement within 7 days. Once a fix is ready, it is released with an advisory that credits you, unless you prefer otherwise.

## Supported versions

Before 1.0, only the latest release receives security fixes.
