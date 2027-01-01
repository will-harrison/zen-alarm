# Change log

Everything that changed in ZenAlarm, newest first, with the [decision](decisions/README.md)
behind it where there is one. The short version for users is in [BUILD_NOTES.md](BUILD_NOTES.md).

A TestFlight build is named by its version and build number, like 1.0 (27). Dates are US
Central. The Android app is in the same repo and isn't released yet.

## Unreleased

- Fixed: two changes at once could leave alarms in iOS that the app didn't know about, so an alarm turned off right
  after it was turned on still rang. Opening the app could also show "Something went wrong" although nothing had. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- Fixed: a timer cancelled on the Lock Screen kept counting down in the app, although it wouldn't ring. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- Fixed: when iOS sends no sound at all for a moment, the next hour of the night no longer counts as loud. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- While alarms aren't allowed in Settings, every screen says that nothing will ring, below its title. That notice
  used to lie on top of the title, and Alarms still said when an alarm would ring. Saving an alarm or starting a
  timer says so too. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- Sleep tracking starts listening again after a call, an alarm or new headphones stopped it. Until then it says so,
  and Zen chimes come as notifications. Start sleep during a call says that there's no microphone. It could close
  the app. ([#41](https://github.com/will-harrison/zen-alarm/pull/41), [D86](decisions/README.md#d86))

- Swiping New Alarm or Edit Alarm down no longer closes it once something was changed. Cancel still does. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- The small orange words, such as Choose AM or PM, are dark enough to read in light mode. Their contrast was 2.2 to
  1. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- Start on Timers, Done in Report back and the button in the notice about unreadable alarms have white words. They
  were dark on dark blue in light mode. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- The weekday buttons under Custom take a tap anywhere in a 44 point high area. VoiceOver says the day's name and
  whether it's on. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- VoiceOver says which timer the play button in Recent starts. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- VoiceOver reads an alarm's time as one thing and says that it opens the alarm. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- VoiceOver reads out the line with Undo when it appears. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- A long swipe no longer deletes a night or a recorded sound, or pins a timer, by itself. It shows the button. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- An alarm with Snooze and Smart wake on, and no wake-up set, says under Snooze that it won't have the button. The
  note on wake-up sets says more exactly what Stop silences. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- Zen build-up, the bedtime reminder and the holiday question say so when notifications are turned off, and open
  that setting. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- While a night is tracked, Sleep says what rings next. With no alarm on, it says that nothing will wake you, before
  and after Start sleep. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- While a night is tracked and the device isn't charging, Sleep says that no alarm rings once the battery is empty. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- The button that ends a night is called Stop tracking, keep alarms on. It said I'm awake, which silences a wake-up
  set elsewhere in the app, and here it doesn't. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- Add place says when the search didn't work, for example with no connection. It used to say that nothing was found. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- The arrows between nights don't slide when Reduce Motion is on. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- When iOS doesn't accept an alarm, the message names it and its day, and says how to try again. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- The notes below alarms, timers and settings have one size. Some were larger than what they explained. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- Small gray words, such as when an alarm rings, have the gray of the spec. In light mode their contrast goes from
  3.4 to 4.7 to 1. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- At the largest text sizes, Weekdays and Weekends are whole words on rows of their own, graph labels don't cover
  each other, and Skip tomorrow, the names of wake-up sets and places in World aren't broken in the middle of a
  word. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

- Pause, Resume and Cancel on a running timer are at least 44 points high and wide. ([#41](https://github.com/will-harrison/zen-alarm/pull/41))

## 1.0 (172), January 1, 2027

- New Alarm opens on the next full hour. AM and PM still start empty. Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40))

- A new alarm starts with no repeat. It was weekdays. Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40))

- Once is gone from Repeat. An alarm saved with a date keeps it and rings on it. Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40), [D56](decisions/README.md#d56))

- An alarm's label comes before Repeat. Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40))

- Pin is gone from the edit screen, because it's done in the list. Editing a pinned alarm keeps it pinned.
  Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40))

- Snooze starts at 10 minutes, or at the length two of the last three alarms with a snooze have. The length is a
  menu instead of a stepper. Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40), [D57](decisions/README.md#d57))

- The bedtime reminder can have a Snooze button, with its own usual length. It never comes back once its alarm
  has rung. Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40))

- The name of a wake-up set has a label that stays. Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40))

- Save, Start and Send are never grayed out on iPhone and iPad. They scroll to what's missing. ([#40](https://github.com/will-harrison/zen-alarm/pull/40), [D59](decisions/README.md#d59))

- A Zen build-up can't be longer than the time left, and the timer form offers only the units that fit.
  Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40))

- Under recent timers, the note says how to pin one and no longer explains the list. Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40))

- Timers have no Snooze any more, on the Lock Screen either. Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40), [D58](decisions/README.md#d58))

- A timer's "Label (optional)" is now Timer Name, with a label that stays. Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40))

- Zen starts with 5 chimes instead of 11, and the Steepness slider goes lower. Alarms and recent timers that had
  the old default follow. Android too. ([#40](https://github.com/will-harrison/zen-alarm/pull/40), [D62](decisions/README.md#d62))

- A Zen chime's notification leads with the time its alarm or timer rings. It used to show the chime's own time.
  One for a time that no longer holds goes away. iPhone and iPad only: on Android a chime only sounds. ([#40](https://github.com/will-harrison/zen-alarm/pull/40))

- The note under an alarm's Zen build-up says when its chimes are heard in silent mode. ([#40](https://github.com/will-harrison/zen-alarm/pull/40), [D61](decisions/README.md#d61))

- Pause, Resume and Cancel on a timer check that iOS did it, try again, and say so if it didn't. Before, a
  resume that iOS refused was ignored, and the timer stayed paused without a word. iOS only. ([#40](https://github.com/will-harrison/zen-alarm/pull/40))

- Snooze checks that iOS is counting it down. If not, the app sets a new alarm for the same time. Before, the
  app could show a snooze that iOS never started. iOS only. ([#40](https://github.com/will-harrison/zen-alarm/pull/40))

## 1.0 (157), December 31, 2026

- World puts places in order of their time difference, with your own time in the middle of the screen. On Android as
  well. ([D85](decisions/README.md#d85))

- World highlights the places at your own time and says Your time on them. VoiceOver says it too. On Android as well.

- World spells out the difference, like -2 hours, and says -0 hours instead of same time. Quarter hours are
  exact: +5.75 hours was rounded to +5.8. Android says the same, with the day.

- World's words are part of the shared rules, and a place is deleted by what it is, not where it is in the
  list. Nothing looks different. ([#39](https://github.com/will-harrison/zen-alarm/pull/39))

- Fixed: after midnight on the first of a month, World said Tomorrow for a place where it was still yesterday.

- On World, a swipe shows Delete and waits for a tap, like everywhere else.

## 1.0 (152), December 31, 2026

- iOS: Record loud moments, off by default and for one night at a time, saves short sounds that
  play from the graph. They stay on the device for 7 days. ([#37](https://github.com/will-harrison/zen-alarm/pull/37), [D71](decisions/README.md#d71))

## 1.0 (151), December 31, 2026

- iOS: a night is saved when it starts and every 5 minutes, so one the app never got to stop isn't
  lost. It was only saved on "I'm awake: stop tracking". ([#36](https://github.com/will-harrison/zen-alarm/pull/36), [D48](decisions/README.md#d48))
- iOS: the app asks for the `processing` background mode, because since iOS 18 Apple's sound
  detector stops on a locked phone without it. ([D49](decisions/README.md#d49))
- iOS: each minute keeps how sure the detector was of snoring, and a night says how close anything
  came and for how long there was no answer.
- iOS: time the microphone didn't hear is a gap in the night, not a quiet minute.
- iOS: the sleep graph has a time scale and three noise levels.
- iOS: an explanation of the graph, closed until it's tapped, with a good wake-up time by smart
  wake's own rule.
- iOS: the last 7 days one night at a time. Older nights, and deleting one, moved to All saved nights.
- iOS: a week from bedtime to wake-up in three zones estimated from sound, with averages.
  ([D50](decisions/README.md#d50))
- iOS: Start sleep has white words in light mode too, where they were dark on dark blue.
- iOS: the privacy policy is packed into the app instead of linked to this repo. ([D51](decisions/README.md#d51))

## 1.0 (141), December 31, 2026

- The Alarms screen follows the clock every minute while it's open, so what rings next and in how long stay true.
  ([#38](https://github.com/will-harrison/zen-alarm/pull/38))
- Fixed: a one-time alarm in a silenced wake-up set was turned off for good, so it didn't come back with the others.
- Fixed: an alarm edited while its set was silenced stayed silent, though the edit screen said when it would ring. iPhone and iPad.
- Skip tomorrow is a switch on iPhone and iPad. On, it skips everything due that day. Choose alarms, next to
  it, still skips only some. ([D80](decisions/README.md#d80))
- "I'm up" is a switch on each wake-up set. It goes off by itself after the set's last alarm, and can be turned
  off before that to have the rest ring again, a snooze included. It took the place of Ring again. Android too,
  without the snooze. ([D81](decisions/README.md#d81))
- "I'm up" and Stop silence a wake-up set through its last alarm, not for a flat 4 hours.
- "I'm up" shows from an hour before a wake-up set's first alarm until its last, and while one of them is snoozed.
  ([D82](decisions/README.md#d82))
- "I'm up" doesn't show while a wake-up set's next alarm is skipped.
- "I'm up" is called "I'm awake", on the Lock Screen too.
- Alarms are listed by what rings next. A wake-up set stands where its soonest alarm does, and a skipped day moves an alarm down.
  ([D83](decisions/README.md#d83))
- A line separates all groups on the Alarms screen, not only the alarms with no set.
- An alarm whose next time is skipped is dimmed.
- A wake-up set shows its smart wake zone, and so does an alarm with no set.
- Recent shows each alarm once, keeps the same times together and puts the last used first. Pinned alarms no longer go on top.
  ([D84](decisions/README.md#d84))
- The words under Recent say how to pin an alarm.

## 1.0 (96), December 28, 2026

- "I'm up" ends a snooze in its wake-up set, on the Lock Screen and in the app. It only silenced
  the other alarms, so the snoozed one stayed and rang again. In the app, Undo brings the snooze
  back too. Android's button does the same. ([#33](https://github.com/will-harrison/zen-alarm/pull/33), [D47](decisions/README.md#d47))
- On the Lock Screen, "I'm up" and Cancel snooze are one above the other. Side by side, their
  words broke apart.
- A snooze could be missing from the Alarms screen while it was still counting down, because the
  app went by an old answer from iOS.

## 1.0 (91), December 28, 2026

- On a dimmed Always-On screen, a timer or snoozed alarm says when it rings, like Rings 11:18 AM.
  iOS turned the seconds of the countdown into dashes. ([#32](https://github.com/will-harrison/zen-alarm/pull/32), [D46](decisions/README.md#d46))
- A `try/` branch can go to TestFlight as ZenTest, a second app next to ZenAlarm.
  ([#31](https://github.com/will-harrison/zen-alarm/pull/31), [D45](decisions/README.md#d45))

## 1.0 (85), December 25, 2026

- The 1.5 second hold is out on iPhone and iPad: one tap acts again, and the line with Undo
  stays. So do the two-step swipes. The Confirm with taps setting went with it. ([#30](https://github.com/will-harrison/zen-alarm/pull/30), [D44](decisions/README.md#d44))
- Fixed a crash that tapping a holiday or bedtime reminder could cause: iOS got its answer on
  the wrong thread.

## 1.0 (79), December 24, 2026

- On iPhone and iPad, anything that makes an alarm or timer quieter, later or gone takes a
  1.5 second hold, and most of it can be undone. A full swipe no longer deletes or skips an alarm.
  VoiceOver, Switch Control and a new Confirm with taps setting ask instead. ([#26](https://github.com/will-harrison/zen-alarm/pull/26), [D43](decisions/README.md#d43))
- A silenced wake-up set has a Ring again button.
- A new alarm always opens as one, with AM or PM left for you to choose.

## 1.0 (77), December 24, 2026

- Skip tomorrow on iPhone and iPad: one screen skips a day for every repeating alarm, by
  wake-up set or one by one. From midnight to 4 AM it offers the morning ahead. ([#25](https://github.com/will-harrison/zen-alarm/pull/25), [D40](decisions/README.md#d40))
- A silent notification at 8:00 PM before a US holiday asks which alarms to skip. The dates
  are worked out on the device. ([D41](decisions/README.md#d41))
- An alarm says tomorrow is skipped even when it rings once more today, and says when it
  rings next. Android too.
- Swiping an alarm all the way right no longer skips it: tap Skip next.
- Alarms are given to iOS soonest first, so if it takes no more, the furthest ones wait.
- The Sleep screen says which day smart wake is for, when that isn't today.
- A [privacy policy](PRIVACY.md), linked from the Sleep screen and from Report back.
  ([#24](https://github.com/will-harrison/zen-alarm/pull/24), [D39](decisions/README.md#d39))
- A past night can be deleted by itself on iPhone and iPad.
- The Report back form names the companies that handle a report before it's sent.
- The app and its Lock Screen extension carry Apple's privacy manifest.

## 1.0 (58), December 23, 2026

- Smart wake is a setting of an alarm or its whole wake-up set, not of the Sleep screen. It
  can ring up to an hour before the set's first alarm. The alarms themselves stay as they're set. ([#19](https://github.com/will-harrison/zen-alarm/pull/19), [D27](decisions/README.md#d27), [D30](decisions/README.md#d30))
- With smart wake on, nothing rings after the set's last alarm, snoozes included.
- The Sleep screen has one Start sleep button, and shows which alarm smart wake will use tonight.
- A bedtime reminder with a Start sleep button, and a Start sleep action for Shortcuts, Siri
  and the Action button on iPhone. ([D28](decisions/README.md#d28))
- If sleep can't start, the app says why, and you can try again. The alarms ring either way.
- The Sleep tab stays, with past nights under Start sleep. ([D37](decisions/README.md#d37))
- A job that files feedback sent through TestFlight next to the reports from Report back. It
  isn't switched on yet. ([#22](https://github.com/will-harrison/zen-alarm/pull/22), [D38](decisions/README.md#d38))
- The report service moves to Node 26, and the builds to current GitHub Actions. ([#20](https://github.com/will-harrison/zen-alarm/pull/20), [#21](https://github.com/will-harrison/zen-alarm/pull/21))

## 1.0 (53), December 23, 2026

- Report back on iPhone and iPad: a button on every screen sends a bug, crash, confusing
  spot or idea, with a screenshot if wanted. A small service in `report-service/` checks
  that each report comes from the app and files it as an issue in a private repo.
  ([#15](https://github.com/will-harrison/zen-alarm/pull/15), [D36](decisions/README.md#d36),
  [plan and threat model](report-back.md))

## 1.0 (49), December 23, 2026

- Zen is a switch on a timer, off until it's turned on, and the Zen tab is gone. The tabs are
  Alarms, Timers, Sleep and World. ([#18](https://github.com/will-harrison/zen-alarm/pull/18), [D29](decisions/README.md#d29))
- A timer set by end time can end on a later day. Longer than a day, it rings as an alarm
  set for that date. ([D35](decisions/README.md#d35))
- Pausing a timer moves its Zen chimes with it.
- Zen countdowns running when the app updates become timers, with the same end and chimes.

## 1.0 (43), December 23, 2026

The app works the same as 1.0 (38).

- TestFlight shows what changed in each build, sent from the build notes after every
  upload. If sending fails, the build still goes out and the run shows the failure. ([D33](decisions/README.md#d33))
- Added a [docs](README.md) folder with a tester guide, the build notes, this change log
  and the decision log, filled in from the start. ([D33](decisions/README.md#d33))
- A pull request that changes an app has to update this file and what testers read, or say
  that nothing changes for them. ([D34](decisions/README.md#d34))

## 1.0 (38), December 23, 2026

The fixes from the first test on a real iPhone, on both platforms. ([#13](https://github.com/will-harrison/zen-alarm/pull/13))

- Saved alarms survive updates. Files from older versions always load, one unreadable alarm
  can't take the rest with it, and a file the app can't read is kept, never saved over. ([D31](decisions/README.md#d31))
- Fixed on iPhone and iPad: an alarm with snooze off is now scheduled, so it rings.
- Fixed: smart wake never rings after the set time.
- Snooze is a switch, off for new alarms. Saved alarms keep theirs. ([D24](decisions/README.md#d24))
- Repeat has None, Once and Custom, then Weekdays, Weekends and Every day. ([D25](decisions/README.md#d25))
- Alarms are grouped by named wake-up set, with one Next line on top. ([D26](decisions/README.md#d26))
- A paused timer's end time keeps moving, and stays right after resuming.
- A new timer goes to the top and stands out for its first minute. Every timer shows a bar
  of the time left.
- A Zen build-up can start right away.
- Tapping an empty list starts a new entry, `+` sits on the title's row, and the time until
  an alarm rings has its own line.
- Tests drive the iPhone app in a simulator and keep its screenshots.

## 1.0 (27), December 23, 2026

The app works the same as 1.0 (1).

- The version is 1.0, so TestFlight offers this build as an update to the first one. ([#12](https://github.com/will-harrison/zen-alarm/pull/12), [D23](decisions/README.md#d23))

Found later in this build and both earlier ones, and fixed in 1.0 (38):

- An alarm with snooze off (0 minutes) isn't scheduled, so it doesn't ring.
- Smart wake can ring up to 3 minutes after the set time.

## 0.1.0 (22), December 23, 2026

The app works the same as 1.0 (1). It counts as an older version, so TestFlight may not offer it.

- Each upload has its own build number, checked before it's sent. ([#11](https://github.com/will-harrison/zen-alarm/pull/11), [D22](decisions/README.md#d22))
- TestFlight builds from `main` sign with automatic signing and one registered device.
  ([#10](https://github.com/will-harrison/zen-alarm/pull/10), which took back [#8](https://github.com/will-harrison/zen-alarm/pull/8), [D21](decisions/README.md#d21))

## 1.0 (1), December 23, 2026

The first TestFlight build. It came from a branch that tested another way to sign
([#9](https://github.com/will-harrison/zen-alarm/pull/9), closed without merging).

**The apps** ([#1](https://github.com/will-harrison/zen-alarm/pull/1), December 11)

- Two native apps, Swift for iPhone and iPad and Kotlin for Android, replace the Expo
  starter. ([D3](decisions/README.md#d3), [D4](decisions/README.md#d4), [D19](decisions/README.md#d19))
- Alarms: AM or PM is always your choice ([D6](decisions/README.md#d6)), one-tap repeats
  ([D7](decisions/README.md#d7)), skipped days ([D8](decisions/README.md#d8)), a list that
  clears itself ([D9](decisions/README.md#d9)), snooze you can cancel ([D10](decisions/README.md#d10))
  and wake-up sets ([D11](decisions/README.md#d11)).
- Timers by length or end time. ([D12](decisions/README.md#d12))
- Zen countdowns, and a Zen build-up on any alarm. ([D13](decisions/README.md#d13), [D14](decisions/README.md#d14))
- Sleep tracking with smart wake. ([D15](decisions/README.md#d15))
- World clock for any place. ([D16](decisions/README.md#d16))
- New light colors, and Inconsolata for numbers. ([D17](decisions/README.md#d17))
- GitHub builds and tests both apps on every change. ([D5](decisions/README.md#d5))

**Before the first upload** (merged December 23)

- Every merge to `main` that changes the iOS app uploads to TestFlight. ([#3](https://github.com/will-harrison/zen-alarm/pull/3), [D18](decisions/README.md#d18))
- The remaining numbers inside sentences use Inconsolata, and the Lock Screen uses the
  app's fonts. ([#4](https://github.com/will-harrison/zen-alarm/pull/4), [D17](decisions/README.md#d17))
- Each change also builds the version made for real devices. ([#4](https://github.com/will-harrison/zen-alarm/pull/4))
- Shared rules, weekly dependency updates and a scan for leaked secrets. ([#5](https://github.com/will-harrison/zen-alarm/pull/5), [D20](decisions/README.md#d20))

## Expo starter, December 16 to 17, 2025

Never released, and replaced on December 11, 2026.

- Project created with Expo. ([D1](decisions/README.md#d1))
- Montserrat and Gabarito, the theme colors, and a few layout and text components, shown
  on a placeholder screen. The fonts and dark colors carried over. ([D17](decisions/README.md#d17))
