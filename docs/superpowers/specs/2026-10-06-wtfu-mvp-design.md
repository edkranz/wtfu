# WTFU — "Wake the f\*\*\* up!" — MVP design

Date: 2026-10-06 · Owner: Ed Kranz · Status: draft for review

## 1. What and why

An iPhone alarm you can't sleep through. It keeps ringing until you get out of bed and scan something you registered earlier: an NFC tag, a barcode or a QR code. Existing third-party alarm apps are easy to kill or mute. WTFU is built directly on Apple's **AlarmKit** (iOS 26.1+), so its alarms are real system alarms. It doesn't use any forked alarm code.

**Success criteria**
- On a real morning, the only ways to stop WTFU ringing are a successful scan or the deliberately tedious escape phrase.
- Silencing methods (slide to stop, volume button, swiping the Live Activity away, force-quitting the app) buy at most ~30 s.
- No alarm rings when you're away from home, unless you turn that on.
- Setting an alarm and registering a code are obvious with almost no text on screen.

**Audience:** Ed first (personal daily use, TestFlight). The App Store is possible later but isn't a goal of this MVP.

## 2. Platform facts this design rests on

Verified on device in `spikes/alarmkit-behaviour/` (see its README):

- The system always shows a stop control; apps can't remove it. Volume-down and Live Activity dismissal also silence the alarm.
- `stopIntent` usually runs on stop but not always, so it can only be an optimisation.
- A **pre-scheduled chain of alarms** beats every silencing method. Each follow-up is already registered with the OS.
- A custom secondary button running an intent that calls `AlarmManager.countdown(id:)` gives a 30 s snooze and opens the app (after Face ID).
- Tapping the ringing alarm opens the app through the Live Activity's `widgetURL`.
- At least 1000 alarms can be scheduled. Alarms survive force-quit.
- `openAppWhenRun` is deprecated in the iOS 26 SDK. Use `supportedModes` (foreground) instead.

## 3. Core mechanism: the chain

An **alarm** (time + repeat days + accepted codes) produces **occurrences** (one per day it fires). Each occurrence is scheduled as a **chain** of fixed-date AlarmKit alarms:

- The primary alarm fires at time T, then follow-ups fire every **interval** (default 30 s) until T + **duration** (default 60 min): 121 alarms per occurrence at the defaults.
- A successful scan or escape **dismisses** the occurrence, which cancels every remaining alarm in its chain.
- The chain ends on its own at T + duration, so a lost tag or a day away doesn't mean ringing all day.
- Every chain alarm uses the same presentation:
  - title "Wake the f\*\*\* up!"
  - secondary button **Scan** (`.custom`) running `ScanIntent`, which calls `countdown(id:)` (`postAlert` = 30 s) and opens the app on the scanner
  - `stopIntent` = `SyncIntent` (runs a sync when iOS delivers it)
  - default system sound

**Scan grace:** while the scanner is on screen, the app holds the chain back so it doesn't ring mid-scan. It keeps a `pausedUntil` = now + 30 s, renewed every 10 s while the scanner is visible. Sync drops any chain alarm due before `pausedUntil` and schedules one at `pausedUntil`. Grace is capped at **2 min per occurrence** (configurable). Once the cap is used up, the chain resumes on schedule.

**Scheduling horizon:** chains (all follow-ups) are scheduled for the **next 2 occurrences** across all alarms. Only **primary** alarms are scheduled for the following 7 days, so an alarm still rings if the app hasn't run for a while. Hard budget: 600 scheduled AlarmKit alarms, with nearest-first priority. The app runs sync every time it opens, and you have to open it every morning to scan, so the horizon stays topped up.

## 4. The wake-up flow

1. **Ringing (system UI):** "Wake the f\*\*\* up!", slide to stop, **Scan**.
2. **Scan** silences for 30 s (countdown). Our Live Activity shows a big countdown and a Scan button. Face ID unlock opens WTFU on the scanner.
   - Tapping the alarm itself, or opening WTFU any other way while an occurrence is active, also goes straight to the scanner.
3. **Scanner:** camera or NFC (mode rules in §5). A wrong code shows "*Wrong code*" briefly. The bottom bar shows the next-ring countdown, *Lost it?*, and a button to switch mode.
4. **Correct code:** the occurrence is dismissed and the chain is cancelled. "Good *morning.*" shows the stop time and minutes taken.
5. **Silenced any other way:** the next chain alarm rings within ≤ interval.

## 5. Codes

A **code library** of named codes, registered once. Kinds and how each one matches:

| Kind | Stored | Matches when |
|---|---|---|
| `nfcUID` | tag identifier (hex) | identifier read equals stored |
| `nfcNDEF` | SHA-256 of the existing NDEF message | message hash equals stored |
| `nfcWTFU` | UUID written by WTFU to a blank tag | WTFU record UUID equals stored |
| `barcode` | symbology + payload | both equal exactly (covers QR) |

**Registering an NFC tag** (Core NFC, `NFCTagReaderSession`, polling ISO 14443 / 15693; FeliCa / ISO 18092 needs per-system-code entitlements and is out of scope):
1. Read the identifier (MIFARE `identifier`, ISO 15693 `identifier`, FeliCa `currentIDm`). Tap twice: if both reads match, store it as `nfcUID`.
2. If the identifier changes between taps (randomised):
   - tag has an NDEF message → `nfcNDEF` (read-only; we never write to it)
   - tag is blank and writable → ask "Write to this tag?" and on yes write an `nfcWTFU` record
   - otherwise → "This tag can't be used".
3. ISO 7816 cards (bank cards, passports) and phones aren't supported in the MVP.

**Registering a barcode or QR code:** VisionKit `DataScannerViewController`, all barcode symbologies.

**Alarms and codes:** each alarm accepts **Any registered code** (the default; codes added later join automatically) or a chosen subset. If you delete the last code an alarm was limited to, that alarm goes back to Any. You can't create an alarm until at least one code exists.

**Scanner mode at wake time:**
- the alarm accepts only NFC codes → the NFC session starts immediately
- it accepts only barcode or QR codes → camera, with no Tag button
- it accepts both → opens in the mode of the code that dismissed your most recent occurrence (camera the first time). The other mode is one tap away.

## 6. Locks (anti-cheat)

While an occurrence is active (between T and T + duration, not yet dismissed), the following are **locked**:
- editing, disabling or deleting its alarm
- adding, editing or deleting codes
- changing chain settings, grace or the escape phrase
- switching away mode, by location or by Shortcut. Away changes only affect occurrences that haven't started yet.

The App Intents (§9) enforce the same locks.

## 7. Escape hatch

From the scanner, *Lost it?* opens the escape screen. You type the phrase exactly: case-sensitive, surrounding whitespace trimmed, **paste blocked**. The default phrase is "I am a lazy sack and I accept the consequences" and can be changed in Settings. It dismisses **today's occurrence only**, and every use is recorded in the wake log.

## 8. Home and away

- **Home:** set in Settings with "use current location", radius 150 m. Monitored with `CLMonitor` (`CircularGeographicCondition`), which needs **Always** location permission.
- **Default when away: skip.** No chain and no alarm for occurrences that start while you're away. The setting **When away: Skip / Ring** switches to a single primary alarm with no chain and no scan needed.
- **Fail-safe:** if home isn't set, permission is missing, or the state is unknown, WTFU treats you as **home**, so the alarm still rings.
- Location events trigger a sync. A manual away override is available through the App Intent (§9).

## 9. Automation (App Intents and Shortcuts)

- **Create alarm** (time, repeat days)
- **Set alarm on/off**
- **Get next alarm**
- **Away mode** (On / Auto)

All of them respect the §6 locks and refuse with a clear error. There's no intent that dismisses or cancels an active occurrence.

## 10. Settings (defaults; all user-configurable)

| Setting | Default |
|---|---|
| Re-ring every | 30 s (15 s – 5 min) |
| For up to | 60 min (10 – 120 min) |
| Scan grace | 2 min per occurrence (0 – 5 min) |
| When away | Skip |
| Home | not set (treated as home) |
| Escape phrase | "I am a lazy sack and I accept the consequences" |

The chain interval and duration can be overridden per alarm. The other settings are global.

## 11. Design

The mockups are on the canvas "WTFU app mockups": https://claude.ai/artifact/GE1CYA7F8JTssPZQmpRL23 . The screens are Alarms, Edit alarm, Codes, Register tag, Settings, Logo + app icon, Ringing (system), Silenced Live Activity, Scanner, Escape phrase and Good morning.

- **Editorial monochrome, Co-Star-like.** Black ground (#000) and white text (#FFF), with 1 px hairlines (#4D4D4D). Muted text #9A9A9A, disabled #6B6B6B.
- **Wake screens invert.** The scanner and Good morning screens use a white ground, black text and #5C5C5C muted text.
- **Type:** *Instrument Serif* (roman and italic) for display text, times and values; *Geist* Light for UI text. Both are OFL-licensed and bundled in the app.
- **Logo:** two lines, "Wake the" / "*f\*\*\** up!", with a fine-line four-point sparkle. App icon: the wordmark on black.
- **Minimal text.** Icons only in the tab bar and for close/save. No explanatory copy, and every icon-only button has an accessibility label.
- **Dark only,** except the inverted wake screens.

**First run** (not mocked; same style): allow alarms → register your first code → set your first alarm. Location setup is optional, later, in Settings.

## 12. Architecture

```
WTFU (app, SwiftUI + SwiftData, iOS 26.1+, iPhone)
├── Packages/WTFUCore   pure Swift, no AlarmKit/UIKit/CoreLocation imports
│   ├── ChainPlanner      alarms + settings + away state + dismissals + pausedUntil + now → [PlannedAlarm]
│   ├── Reconciler        desired [PlannedAlarm] vs scheduled IDs → (add, cancel)
│   ├── CodeMatcher       scan result → matching Code?
│   ├── EscapePhrase      exact-match check
│   ├── ScannerModePicker accepted codes + last dismissal → camera / nfc
│   └── LockPolicy        is X allowed now?
├── App services (behind protocols, so tests use fakes)
│   ├── AlarmScheduling   wraps AlarmManager (schedule, cancel, alarms, updates)
│   ├── HomeMonitoring    wraps CLMonitor → away state stream
│   ├── NFCReading        wraps NFCTagReaderSession (read id / NDEF, write WTFU record)
│   └── BarcodeScanning   wraps DataScannerViewController
├── SyncEngine            the ONLY place that schedules: plan → reconcile → apply
└── WTFULiveActivity (widget extension): countdown + Scan; widgetURL wtfu://scan?alarm=<id>
```

**Sync is idempotent.** Every AlarmKit ID is derived deterministically from a hash of (alarm id, fire date, role), so running the same plan twice is a no-op. Sync runs on:
- app launch and foreground
- any model change
- scan success or escape
- `ScanIntent` and `SyncIntent`
- location events
- background app refresh (`BGAppRefreshTask`)
- significant time change and time zone change
- AlarmKit authorization change

Chains are scheduled as fixed dates computed in the current time zone. Time zone and clock changes trigger a resync.

**Data (SwiftData)**
- `Alarm`: id, hour, minute, weekdays (empty means once, with a date), label, enabled, acceptedCodes (`.any` or ids), interval?, duration?
- `Code`: id, name, kind (table in §5), createdAt
- `WakeEvent`: alarmId, occurrenceStart, dismissedAt, method (scan(codeId) / escape), ringsHeard (number of chain alarms whose fire date ≤ dismissedAt)
- `GraceState`: occurrenceStart, consumed, pausedUntil

Settings live in `UserDefaults`.

**Permissions and entitlements**
- `NSAlarmKitUsageDescription`
- `NSSupportsLiveActivities`
- NFC Tag Reading (formats TAG, NDEF) + `NFCReaderUsageDescription`
- `NSCameraUsageDescription`
- `NSLocationWhenInUseUsageDescription` + `NSLocationAlwaysAndWhenInUseUsageDescription`
- background task identifier for app refresh

## 13. Errors and edge cases

| Case | Behaviour |
|---|---|
| AlarmKit permission denied | Alarms screen shows one blocking row linking to Settings. Nothing is scheduled. |
| Camera / NFC unavailable | That scanner mode is hidden. If no usable mode is left, show the escape screen. |
| `maximumLimitReached` | Planner budget prevents it. If it happens anyway, drop the furthest-out chains first, log it, and resync. |
| Phone off during alarm | The chain resumes when the phone is on again, if still within the duration. |
| App deleted | iOS removes its alarms. Accepted: deleting the app is a deliberate act. |
| Alarm edited for a future time while a different occurrence is active | Allowed. Only the active occurrence's alarm is locked. |
| Two alarms overlap | Each runs its own chain. A scan accepted by both dismisses both. |
| Daylight saving | Occurrence times are recomputed in local time; resync on significant time change. |

## 14. Testing

- **WTFUCore unit tests (Swift Testing)**
  - ChainPlanner: counts, end, away-skip, ring-once, grace shifting and cap, horizon and budget, DST days
  - Reconciler and SyncEngine against a fake AlarmScheduling, including idempotency
  - CodeMatcher, EscapePhrase, ScannerModePicker, LockPolicy
- **App:** a few SwiftUI previews and snapshot-free smoke UI tests (launch, create alarm).
- **On-device checklist** (manual, once per release): ring → Scan → scanner, every silencing method followed by a re-ring, NFC (UID, NDEF and blank tags), barcode, QR, escape, away skip, force-quit.

## 15. Project, repo and CI

- **Bundle IDs and team:** `au.kranz.wtfu` and `au.kranz.wtfu.liveactivity`, team `G7M3U84J7A`.
- **Project:** XcodeGen `project.yml` is the source of truth, and the generated `.xcodeproj` is committed (Xcode Cloud needs no extra setup). WTFUCore is a local Swift package, and its tests run in the app scheme's test plan.
- **Repo:** private GitHub `edkranz/wtfu`. Never use the work (Panasonic) account.
- **Xcode Cloud** (Ed connects the repo; steps provided at the end of the build):
  - *PR* workflow: build + test on pull requests to `main`
  - *Release* workflow: on `main`, test + archive + TestFlight (internal)
- Throwaway spikes live in `spikes/` and are never imported by the app.

## 16. Out of scope for the MVP

- Requiring several codes in sequence
- Custom alarm sounds
- iPad, Apple Watch app, Home Screen widgets
- Lock Screen control / Action button shortcut
- Stats and streaks beyond the wake log
- Accounts, sync, Android
- Localisation (English only)

## 17. Risks to check first (plan task 1, on device)

1. Does `CLMonitor` wake a force-quit app on exit or entry, and how quickly?
2. Can an `NFCTagReaderSession` start automatically when the scanner appears after an intent-driven launch?
3. Do the bundled fonts render in the Live Activity?
4. Does `supportedModes`-based foreground opening behave the same as the spike's `openAppWhenRun`?
