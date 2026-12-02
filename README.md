# WTFU — Wake the f\*\*\* up!

An iPhone alarm (AlarmKit, iOS 26.1+) that keeps ringing until you scan a registered NFC tag, barcode or QR code.

- Design: `docs/superpowers/specs/2026-10-06-wtfu-mvp-design.md`
- Plan: `docs/superpowers/plans/2026-10-06-wtfu-mvp.md`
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

## Software factory

Issues you open on `edkranz/wtfu` are built by Claude in GitHub Actions, reviewed by a second Claude run and squash-merged; Xcode Cloud's Release workflow then archives the merge to TestFlight.

- `.github/workflows/factory.yml`: picks up an issue you opened, posts a plan, implements it on `factory/issue-N` and opens a PR.
- `.github/workflows/ios-build.yml`: PR check on macos-26 (WTFUCore tests, `WTFU.xcodeproj` in sync with `project.yml`, unsigned simulator build).
- `.github/workflows/factory-review.yml`: waits for checks, guards owner-only paths (`.github/`, `.software-factory/`, `appstore/`, entitlements, privacy manifests, signing and version settings), runs the independent review, merges, then watches the Xcode Cloud check on the merge commit.
- `.github/workflows/factory-sweep.yml`: retries runs cut off by a Claude usage limit (hourly) and resumes issues deferred by the daily cap (21:00 UTC).
- `.software-factory/`: the factory's skills, policy and records.

Switches: repository variable `FACTORY_ENABLED=true` turns it on; label `factory:skip` excludes an issue; any open `factory:incident` issue halts pickup. At most 6 new builds a day and 2 repair attempts per PR, then `factory:needs-human`.

One-off setup: add the `CLAUDE_CODE_OAUTH_TOKEN` secret (from `claude setup-token`), make sure the Claude GitHub App can access this repository, then set `FACTORY_ENABLED` to `true`.
