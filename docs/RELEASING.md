# Publishing a new version

Version numbers read `big.new.fix`: 1.2.0 adds something, 1.1.1 only repairs something.

1. Put the new number in `VERSION` and describe the changes at the top of `CHANGELOG.md`.
2. `bash scripts/test.sh` must end in PASS.
3. `bash scripts/release.sh` makes the files in `dist/`.
4. Commit and push, then:

```bash
gh release create "v$(cat VERSION)" dist/Hushfall.dmg dist/Hushfall.zip dist/SHA256SUMS.txt --title "Hushfall $(cat VERSION)" --notes-file CHANGELOG.md
```

The download button in the README always points at the newest release, so keep the file names unchanged.
