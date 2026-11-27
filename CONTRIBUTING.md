# Contributing

Thank you for helping.

1. Run `bash scripts/test.sh` before and after your change. It ends in PASS or FAIL.
2. A new feature gets an automatic check in `Sources/SelfTest.swift` (no screen needed) or
   `Sources/UITest.swift` (needs a screen), and a line in `docs/TESTING.md` if only a person can judge it.
3. Draw new artwork in code, and make it your own. Please do not add pictures, sounds or designs taken from
   other products.
4. Keep it light: no third-party libraries, no network access.

## Easy places to start

- A new scene: copy an entry in `Sources/Themes.swift`.
- A new hat: add it to `hats` in `Sources/FriendArt.swift`, then a `case` in `drawHat`.
- Tuning how something moves: `Sources/Motion.swift`.
