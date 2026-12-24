# Build notes

What each TestFlight build changes, for testers. The next upload sends the top section to
TestFlight's "What to Test", with "What to try" from the [tester guide](TESTER_GUIDE.md).
Keep it to plain text and "- " lists. The full history is in the [change log](CHANGELOG.md).

## Next build

New in this build:
- You can now read what changed in each build right here in TestFlight. The app works the same as the last build.

Known problems, with fixes on the way:
- An alarm with snooze off doesn't ring. Keep snooze at 1 minute or more for now.
- Smart wake can ring up to 3 minutes after your set time.

## 1.0 (27), December 23, 2026

- The app works the same as the first build. This one only fixes the version number, so updates reach you.

Known problems, with fixes on the way:
- An alarm with snooze off doesn't ring. Keep snooze at 1 minute or more for now.
- Smart wake can ring up to 3 minutes after your set time.

## 0.1.0 (22), December 23, 2026

- The app works the same as the first build. If you have 1.0 (27) or later, use that one.

## 1.0 (1), December 23, 2026

The first test build. It needs iOS or iPadOS 26.1 or later.
- Alarms: you always choose AM or PM, and the app tells you when it will ring. Skip a day without turning the alarm off, and put backup alarms in a wake-up set that goes quiet once you're up.
- Timers: set a length, or the time it should end.
- Zen: chimes that come closer together until your deadline.
- Sleep: listens for snoring and movement, and can wake you in light sleep before your set time. Sound stays on your phone and is never recorded.
- World: clocks for any place you can name.
