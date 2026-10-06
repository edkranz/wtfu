# Spike: AlarmKit behaviour (throwaway)

Throwaway test app used on 2026-10-06 to find out what AlarmKit (iOS 26.1+) actually lets a third-party app control. **Not production code — don't build on it.** Regenerate with `xcodegen generate`; signs with team `G7M3U84J7A`.

## Findings (Ed's iPhone)

| Question | Result |
|---|---|
| Can we hide the Stop control? | No. `AlarmPresentation.Alert.stopButton` is deprecated in 26.1; the system always shows slide-to-stop. Volume-down, the Live Activity ✕ and swiping the Live Activity away also silence. |
| Does `stopIntent` run on stop? | Usually (6 of 7 stops: lock-screen slide, volume button). Not when dismissed while opening the app. Helpful, not guaranteed. |
| Does a pre-scheduled chain beat every silencing method? | Yes. Each follow-up rang out loud regardless of how the previous one was silenced. Cancelling the chain from the app worked. |
| Custom secondary button (`.custom` + intent with open-app + `AlarmManager.countdown(id:)`) | Works: alarm goes to a 30 s countdown and the app opens. The intent runs only after Face ID unlocks the phone. |
| Tapping the ringing alarm | Opens the app via the Live Activity's `widgetURL`, including the alarm ID. |
| `.countdown` secondary behaviour | Re-alerts after `postAlert` (30 s). The `secondaryIntent` also runs, without opening the app. |
| Capacity | ≥ 1000 scheduled alarms without `maximumLimitReached`. |
| Force-quit app | Alarms still fire; intents still run. |
| Our Live Activity during countdown | Shows on Lock Screen and Dynamic Island; its link opens the app. |

Note: `alarmUpdates` events arrive batched when the suspended app is woken, so their log timestamps reflect delivery time, not when the state changed.
