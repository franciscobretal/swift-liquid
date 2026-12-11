## What this changes

<!-- One change, in plain words. Link the issue it closes. -->

## How it is tested

<!-- Unit, end-to-end, conformance, fuzz: which layers, and the limit breach tests if a limit is touched. -->

## Checklist

- [ ] `swift build --build-tests -Xswiftc -warnings-as-errors` and `swift test` pass
- [ ] `swift format lint --strict --recursive Sources Tests Fuzz` is clean
- [ ] Coverage of `Sources/` stays at or above the floor (`scripts/coverage`)
- [ ] No `!`, `try!`, `as!`, `fatalError`, `precondition` or `unsafe` APIs in `Sources/`
- [ ] Public declarations are documented and `CHANGELOG.md` has a line under *Unreleased*
- [ ] Any deliberate difference from Shopify Liquid is explained here and in the conformance skip list
