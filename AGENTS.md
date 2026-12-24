# ZenAlarm rules for agents

Follow `STANDARDS.md` in this folder first; it holds the rules shared by all
of these repos. This file adds what is specific to ZenAlarm. Read `README.md`
and `SPEC.md` before changing code: `SPEC.md` holds every product rule.

## Stack and idioms

- **Two native apps, one set of rules.** iOS is the priority.
  - `ios/`: Swift, SwiftUI, AlarmKit, iOS 26.1+. The Xcode project is
    generated from `ios/project.yml` by XcodeGen; never commit a
    `.xcodeproj`. Alarm, timer and chime rules live in the local package
    `ios/Packages/ZenCore` with its own tests; the app target stays thin.
  - `android/`: Kotlin, Compose, Android 10+. The same rules live in the
    `android/core` module with its own tests.
- **A rule change lands in both cores** (`ZenCore` and `android/core`) in the
  same pull request, with matching tests, unless `SPEC.md` says the platforms
  differ.
- **No Mac.** Everything builds and tests on GitHub Actions (`ios.yml` on a
  cloud Mac, `android.yml` on Linux). A change that can't be checked there
  isn't done.
- **Tests:** Swift Testing on iOS; JUnit on Android.
- **Styling:** fonts and colors come from `ios/ZenAlarm/Theme` and the Android
  theme, never hard-coded in a view (STANDARDS.md S7). Bundled fonts keep
  their license file in `fonts/`.

## Commands

- iOS: `swift test` in `ios/Packages/ZenCore`, then `xcodegen generate` and
  `xcodebuild test` in `ios/` (see `ios.yml`). The UI tests' pictures are in the
  run's `screenshots` artifact.
- Android: `gradle :core:test :app:testDebugUnitTest :app:assembleRelease`
  in `android/`.

## Today

- The OpenDyslexic option (STANDARDS.md S6) is not built yet. It needs the
  font files and license in `fonts/` and a toggle in both apps' settings.
- TestFlight uploads need four repo secrets (see `README.md`); never put
  their values anywhere in the repo.

## Project checks

- [ ] A rule change updates both cores and both test suites, or `SPEC.md`
      says why not.
- [ ] A change to anything the app saves loads every file in
      `ios/ZenAlarmTests/SavedStates` and `android/app/src/test/resources/saved-states`
      whole. New fields are optional or have a default. Add a sample in the form
      the last released build writes, if it isn't there yet. Never edit an old one.
- [ ] Both workflows pass.
