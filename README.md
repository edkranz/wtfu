# WTFU — Wake the f\*\*\* up!

An iPhone alarm (AlarmKit, iOS 26.1+) that keeps ringing until you scan a registered NFC tag, barcode or QR code.

- Design: `docs/superpowers/specs/2026-10-06-wtfu-mvp-design.md`
- Plan: `docs/superpowers/plans/2026-10-06-wtfu-mvp.md`
- Mockups: https://claude.ai/artifact/GE1CYA7F8JTssPZQmpRL23
- Before a release: `docs/device-checklist.md`

## Develop

```bash
brew install xcodegen
xcodegen generate
open WTFU.xcodeproj
swift test --package-path Packages/WTFUCore
```

`project.yml` is the source of truth. Regenerate after changing it, and commit `WTFU.xcodeproj` too. All alarm logic lives in `Packages/WTFUCore` (pure Swift, unit-tested); the app target is SwiftUI + AlarmKit/NFC/camera/location glue.

## Xcode Cloud setup (one-off)

1. Open `WTFU.xcodeproj` in Xcode → Integrate menu → Create Workflow…, choose the WTFU product and grant access to `edkranz/wtfu` on GitHub.
2. Edit the default workflow and name it **PR**:
   - Start condition: pull request changes, source branch any, target `main`.
   - Action: Test, scheme `WTFU`, destination iPhone 17 Pro (latest iOS).
3. Duplicate it and name the copy **Release**:
   - Start condition: branch changes on `main`.
   - Actions: Test (as above) + Archive (iOS, scheme `WTFU`).
   - Post-action: TestFlight Internal Testing, your internal group.
4. App Store Connect needs the app record **au.kranz.wtfu** (create it under Apps → + → New App if Xcode doesn't offer to). Xcode Cloud manages signing for team G7M3U84J7A, including the NFC Tag Reading capability.
