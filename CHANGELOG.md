# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/). Before 1.0, a minor version may change the public API.

## [Unreleased]

### Added

- The architecture, contribution rules, security policy and continuous integration.
- Parsing: the lexer and parser for every standard tag in strict, warn and lax modes, with errors and warnings located by line and column, linear time on hostile input, a JSON nesting cap for `LiquidValue` decoding, and the Golden Liquid suite run parse-only.
- Documentation: a README covering what works today and what is planned, a DocC catalog with articles on getting started, values, limits, syntax modes, errors and Shopify compatibility, and a `DocumentationTests` target that compiles every sample and fails when one has no test. CI uploads the built documentation as an artifact.
