# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/). Before 1.0, a minor version may change the public API.

## [Unreleased]

### Added

- The architecture, contribution rules, security policy and continuous integration.
- Parsing: the lexer and parser for every standard tag in strict, warn and lax modes, with errors and warnings located by line and column, linear time on hostile input, a JSON nesting cap for `LiquidValue` decoding, and the Golden Liquid suite run parse-only.
- The standard filters: all 61 of Shopify Liquid 5, with Shopify's arguments, results and error messages; every value they build checked against `maxAssignBytes` before it is allocated; checked integer and exact decimal arithmetic; HTML-safe results from the escaping filters; and a `date` filter with Ruby's strftime directives that needs no Foundation or time zone database and reads the render's moment and UTC offset from `FilterContext`. Under HTML escaping, filters never let plain text out unescaped and never escape safe HTML twice; `FilterContext` gains `outputEscaping` for that. Filters share the renderer's value semantics: one `to_s`, one Ruby inspection, one equality, one cost model. A DocC article, *Filters*, documents each one.
- Conformance: the Golden Liquid suite rendered, not only parsed, with each case's data and partials and Shopify's behaviour; every case passes except the two for Shopify's stricter mode, and the skip list records the stage at which a listed case fails.
- Documentation: a README covering what works today and what is planned, a DocC catalog with articles on getting started, values, limits, syntax modes, errors and Shopify compatibility, and a `DocumentationTests` target that compiles every sample and fails when one has no test. CI uploads the built documentation as an artifact.
