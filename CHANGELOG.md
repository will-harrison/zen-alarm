# Change log

Everything that changed in ZenAlarm, newest first, with the [decision](docs/decisions/README.md)
behind it where there is one. The short version for users is in [BUILD_NOTES.md](BUILD_NOTES.md).

A TestFlight build is named by its version and build number, like 1.0 (27). Dates are US
Central. The Android app is in the same repo and isn't released yet.

## Unreleased

- TestFlight shows what changed in each build, sent from `BUILD_NOTES.md` after every
  upload. If sending fails, the build still goes out and the run shows the failure. ([D33](docs/decisions/README.md#d33))
- Added this change log, the build notes and the decision log, filled in from the start. ([D33](docs/decisions/README.md#d33))
- A pull request that changes an app has to update this file and what testers read, or say
  that nothing changes for them. ([D34](docs/decisions/README.md#d34))

## 1.0 (27), December 23, 2026

The app works the same as 1.0 (1).

- The version is 1.0, so TestFlight offers this build as an update to the first one. ([#12](https://github.com/will-harrison/zen-alarm/pull/12), [D23](docs/decisions/README.md#d23))

Found later in this build and both earlier ones, with fixes in progress:

- An alarm with snooze off (0 minutes) isn't scheduled, so it doesn't ring.
- Smart wake can ring up to 3 minutes after the set time.

## 0.1.0 (22), December 23, 2026

The app works the same as 1.0 (1). It counts as an older version, so TestFlight may not offer it.

- Each upload has its own build number, checked before it's sent. ([#11](https://github.com/will-harrison/zen-alarm/pull/11), [D22](docs/decisions/README.md#d22))
- TestFlight builds from `main` sign with automatic signing and one registered device.
  ([#10](https://github.com/will-harrison/zen-alarm/pull/10), which took back [#8](https://github.com/will-harrison/zen-alarm/pull/8), [D21](docs/decisions/README.md#d21))

## 1.0 (1), December 23, 2026

The first TestFlight build. It came from a branch that tested another way to sign
([#9](https://github.com/will-harrison/zen-alarm/pull/9), closed without merging).

**The apps** ([#1](https://github.com/will-harrison/zen-alarm/pull/1), December 11)

- Two native apps, Swift for iPhone and iPad and Kotlin for Android, replace the Expo
  starter. ([D3](docs/decisions/README.md#d3), [D4](docs/decisions/README.md#d4), [D19](docs/decisions/README.md#d19))
- Alarms: AM or PM is always your choice ([D6](docs/decisions/README.md#d6)), one-tap repeats
  ([D7](docs/decisions/README.md#d7)), skipped days ([D8](docs/decisions/README.md#d8)), a list that
  clears itself ([D9](docs/decisions/README.md#d9)), snooze you can cancel ([D10](docs/decisions/README.md#d10))
  and wake-up sets ([D11](docs/decisions/README.md#d11)).
- Timers by length or end time. ([D12](docs/decisions/README.md#d12))
- Zen countdowns, and a Zen build-up on any alarm. ([D13](docs/decisions/README.md#d13), [D14](docs/decisions/README.md#d14))
- Sleep tracking with smart wake. ([D15](docs/decisions/README.md#d15))
- World clock for any place. ([D16](docs/decisions/README.md#d16))
- New light colors, and Inconsolata for numbers. ([D17](docs/decisions/README.md#d17))
- GitHub builds and tests both apps on every change. ([D5](docs/decisions/README.md#d5))

**Before the first upload** (merged December 23)

- Every merge to `main` that changes the iOS app uploads to TestFlight. ([#3](https://github.com/will-harrison/zen-alarm/pull/3), [D18](docs/decisions/README.md#d18))
- The remaining numbers inside sentences use Inconsolata, and the Lock Screen uses the
  app's fonts. ([#4](https://github.com/will-harrison/zen-alarm/pull/4), [D17](docs/decisions/README.md#d17))
- Each change also builds the version made for real devices. ([#4](https://github.com/will-harrison/zen-alarm/pull/4))
- Shared rules, weekly dependency updates and a scan for leaked secrets. ([#5](https://github.com/will-harrison/zen-alarm/pull/5), [D20](docs/decisions/README.md#d20))

## Expo starter, December 16 to 17, 2025

Never released, and replaced on December 11, 2026.

- Project created with Expo. ([D1](docs/decisions/README.md#d1))
- Montserrat and Gabarito, the theme colors, and a few layout and text components, shown
  on a placeholder screen. The fonts and dark colors carried over. ([D17](docs/decisions/README.md#d17))
