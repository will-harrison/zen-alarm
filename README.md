# ZenAlarm

A replacement for Apple's Clock app: alarms, timers and a world clock, plus a
Zen-style progressive alarm (chimes that speed up toward a deadline at any
time scale) and overnight sleep tracking with smart wake. See [SPEC.md](SPEC.md)
for every rule and the gripe it fixes.

| | iOS (priority) | Android |
|---|---|---|
| Code | `ios/`: Swift, SwiftUI, AlarmKit, iOS 26+ | `android/`: Kotlin, Compose, Android 10+ |
| Shared rules | `ios/Packages/ZenCore` (unit-tested) | `android/core` (same rules, unit-tested) |
| Build | GitHub Actions on a cloud Mac, no Mac needed | GitHub Actions on Linux |
| Install | TestFlight | APK from the workflow run |

## iOS: getting it on your iPhone (no Mac)

1. **Apple Developer Program** ($99/yr): enroll at developer.apple.com. Approval can take a day or two.
2. **App Store Connect API key**: App Store Connect → Users and Access →
   Integrations → App Store Connect API → generate a key with the *App Manager* role.
   Download the `.p8` file (one chance) and note the Key ID and Issuer ID.
3. **Create the app record**: App Store Connect → Apps → + → New App, bundle ID
   `com.willharrison.zenalarm` (register it first under Certificates, IDs & Profiles →
   Identifiers if it isn't offered), name "ZenAlarm (personal)".
4. **Repo secrets** (GitHub → Settings → Secrets and variables → Actions):
   - `ASC_KEY_ID`, `ASC_ISSUER_ID`
   - `ASC_KEY_P8_BASE64`: the `.p8` file base64-encoded
   - `APPLE_TEAM_ID`: from developer.apple.com → Membership
5. **Run it**: Actions → iOS → Run workflow (TestFlight checked). After about 15 minutes
   the build shows up in the TestFlight app on your phone.

Every push also builds and tests the iOS app on a simulator, which needs no Apple account.

## Android

Every push builds `android/` and runs its tests. The APK is attached to the
workflow run as `zenalarm-apk`. It's signed with a debug key, which is fine for
sideloading but must be replaced before any Play Store release.

## Known limits

- Siri ("set an alarm for 7") and the Health app's sleep schedule still use Apple's Clock.
- iOS: Zen build-up chimes are notifications, so they're silent on a muted phone
  unless sleep tracking is running. The alarm at the end always rings.
  Android plays chimes on the alarm stream, so they sound even when muted.
- iOS (26.1+) draws the alert's Stop control itself (a slider on the Lock Screen), so
  Stop can't be made a button like Snooze there. Android's ringing screen has two
  matching buttons.
- Sleep tracking needs the app left running overnight, phone plugged in.
- "Zen Alarm Clock" is a Now & Zen trademark. Rename before any public release.
