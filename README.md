# ZenAlarm

A replacement for Apple's Clock app: alarms, timers and a world clock, plus a
Zen-style progressive alarm (chimes that speed up toward a deadline at any
time scale) and overnight sleep tracking with smart wake. See [SPEC.md](SPEC.md)
for every rule and the gripe it fixes, and [docs](docs/README.md) for the tester guide,
build notes, change log and decision log.

| | iOS (priority) | Android |
|---|---|---|
| Code | `ios/`: Swift, SwiftUI, AlarmKit, iOS 26+ | `android/`: Kotlin, Compose, Android 10+ |
| Shared rules | `ios/Packages/ZenCore` (unit-tested) | `android/core` (same rules, unit-tested) |
| Build | GitHub Actions on a cloud Mac, no Mac needed | GitHub Actions on Linux |
| Install | TestFlight (iPhone or iPad) | APK from the workflow run |

## iOS: getting it on your iPhone or iPad (no Mac)

A cloud Mac on GitHub Actions builds the app and uploads it to TestFlight. Every
step below works in Safari on an iPad or iPhone. Your device needs iOS or iPadOS
26.1 or later.

1. **Apple Developer Program** ($99/yr): enroll at developer.apple.com and wait for
   Apple's approval email. Every step after this one needs the approved account.
2. **Register the bundle ID**: developer.apple.com → Account → Certificates, IDs &
   Profiles → Identifiers → + → App IDs → App, bundle ID (explicit)
   `com.willharrison.zenalarm`, description "ZenAlarm". No extra capabilities.
3. **Create the app record**: appstoreconnect.apple.com → Apps → + → New App →
   platform iOS, name "ZenAlarm (personal)", bundle ID `com.willharrison.zenalarm`,
   SKU `zenalarm`, access Full.
4. **App Store Connect API key**: App Store Connect → Users and Access →
   Integrations → App Store Connect API → Team Keys (request access first if asked)
   → + → name "GitHub", role **Admin**. Xcode's cloud signing needs Admin; an
   App Manager key fails at export. Note the Key ID and Issuer ID, then download
   the `.p8` file (you get one chance). Never commit it; `.gitignore` blocks `*.p8`.
5. **Team ID**: developer.apple.com → Account → Membership details → Team ID.
6. **Repo secrets**: github.com → this repo → Settings → Secrets and variables →
   Actions → New repository secret, one each:
   - `ASC_KEY_ID`, `ASC_ISSUER_ID`, `APPLE_TEAM_ID`
   - `ASC_KEY_P8`: the whole text of the `.p8` file, from
     `-----BEGIN PRIVATE KEY-----` to `-----END PRIVATE KEY-----`. On an iPad,
     rename the file in Files to `AuthKey.txt`, open it, select all and copy.
     (A base64 copy in `ASC_KEY_P8_BASE64` also works.)
7. **Run it**: Actions → iOS → Run workflow (TestFlight checked). After that,
   every push to `main` that touches `ios/` uploads a new build by itself, then puts the
   newest notes from `docs/` in TestFlight's "What to Test". If only that last job
   fails, open the run and choose Re-run failed jobs. It won't upload again.
8. **Add yourself as a tester**: App Store Connect → ZenAlarm → TestFlight →
   Internal Testing → + → new group, add yourself, and turn on automatic
   distribution so each new build reaches you.
9. **Install**: get the TestFlight app from the App Store, signed in with the same
   Apple Account, and install ZenAlarm from it.

Until the secrets exist, the TestFlight job skips itself with a note instead of
failing. Every push also builds and tests the iOS app on a simulator, which needs
no Apple account.

### Trying a version next to the real app

A branch whose name starts with `try/` goes to TestFlight as **ZenTest**, a second app with its
own orange icon, alarms and settings. It sits next to ZenAlarm on the same phone. Push the branch, or
run the iOS workflow on it, and it uploads after its tests pass. Each upload replaces the one before in ZenTest.

- Set only test alarms in ZenTest, and keep the real ones in ZenAlarm. An alarm set in both rings in both.
- ZenTest starts empty, and asks for alarm, notification and microphone permission itself.
- It has no Report back. Use TestFlight's own Send Beta Feedback.

It needs these once, by the owner of the Apple account:

1. **Register the bundle ID**, as in step 2 above, with `com.willharrison.zenalarm-test` and the
   description "ZenTest".
2. **Create the app record**, as in step 3, with the name "ZenAlarm test version", that bundle ID and the SKU `zentest`.
3. **Add yourself as a tester** of it, as in step 8.

Until then the upload of a `try/` branch fails, and ZenAlarm isn't touched.

On the App Store, every version after the first needs "What's New" text, up to 4000
characters. It can come from the same `docs/BUILD_NOTES.md` sections, joined since the last
release. Nothing sends it yet.

### Taking a change back

Every change is one commit that builds and works by itself, with its tests and docs. Pull requests are
merged with a merge commit, never squashed, so those commits stay on `main`.

- **One change out, the rest in:** `git revert <commit>`, then push to `main`. That makes a new TestFlight build.
  A commit that others build on says so in its message: take those out first, newest first.
- **Back to an earlier build right away:** in the TestFlight app, open ZenAlarm, then Previous Builds.
- Lists in `SPEC.md` and `docs/` can conflict, because changes share them. In the logs, keep the old lines and add
  one that says what was taken out. In the others, take out only that change's words.

## Android

Every push builds `android/` and runs its tests. The APK is attached to the
workflow run as `zenalarm-apk`. It's signed with a debug key, which is fine for
sideloading but must be replaced before any Play Store release.

## Report back

Testers can report a bug, a crash, something confusing or an idea from any screen on
iOS. Reports become issues in a private repo, through the small service in
[report-service/](report-service/README.md). How it stays safe is in
[docs/report-back.md](docs/report-back.md).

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
