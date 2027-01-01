# Decision log

What was decided for ZenAlarm and why, newest first. The [change log](../CHANGELOG.md)
points here by number. A decision can be listed before it's built: the change log says
when it shipped. A new decision takes the next number and goes at the top. When one
replaces another, the old entry stays and says so. A decision that needs more room gets
its own `NNNN-title.md` in this folder, linked from its entry.

This repo is public. Leave out names, contact details, device, team and key IDs, server
names, quotes from chats and open security problems.

Entries up to D32 were written on December 23, 2026 from the spec, the pull requests and
planning notes. Each has the day it was decided or, where that isn't known, the day it
reached `main`.

### D86
**Sleep tracking starts listening again by itself** · 2027-01-01

- **Why:** a call stops the microphone and iOS doesn't start it again. The night, smart wake and the Zen chimes the
  app plays were then gone without a word. The alarms themselves never depended on it.
- **Turned down:** ending the night at the first interruption, which loses the rest of it. A notification that asks
  to open the app, because it could wake someone.
- **Limit:** iOS can refuse to start the microphone while the app is in the background. Then it waits until the app is opened.

### D85
**World clocks line up around your own time** · 2026-12-31

- **Why:** the order says who is behind and who is ahead before you read a number. Your time keeps one
  spot, the middle of the screen, so there is always something to compare with.
- **Your time without a place for it:** on a trip, no saved place may share the phone's time. A row called
  Here fills in from the phone's clock, so nothing needs your location.
- **Turned down:** keeping the order places were added in. Starting the list at the top of the screen, which
  puts your time at the top when every place is ahead.
- **Limit:** with few places, the top of the screen is empty.

### D71
**Loud moments can be recorded, for one night at a time** · 2026-12-31

Until now no sound was ever recorded. This is the one exception, and it has to be asked for each night.
- **Why:** a graph can't say what a peak was. Hearing it can.
- **What's kept:** up to 20 seconds from when it gets 5 times as loud as the quiet room, with 2 seconds from
  before. One every 2 minutes at most and 240 a night, which is at most about 45 MB, and covers 8 hours.
- **Why one night:** a switch that stays on is forgotten, and then records people who weren't told.
- **Protected:** left out of backups and Report back, and unreadable while the phone is locked with a passcode.
  Deleted after 7 days, with their night, or by hand.
- **The name of a sound is guessed when someone looks,** because the detector may not answer on a locked phone
  ([D49](#d49)). Apple's list has no rustling sheets, so below 60% it says it isn't sure.
- **Turned down:** the whole night, which records far more than anyone will play. Recording only what
  the detector knows as snoring, which misses whatever it can't name. A setting for the loudness, until a real night shows
  it's needed.
- **Limit:** a clip can hold a conversation. The screen and the policy say so.

### D84
**Recent shows identical alarms once and deletes none** · 2026-12-31

- **Why:** the same alarm set three times was three rows. An off alarm is the same as another when everything that
  can be set is the same, so nothing that differs is ever hidden.
- **Turned down:** deleting the copies, because tidying a list is no reason to lose a saved alarm. Merging all alarms
  at one time into a row, because Zen or a label is often why there are two. Pinned alarms on top: pinning keeps an alarm,
  and the one used last is the one most likely wanted.
- **Limit:** a copy comes back into view when the row it was behind is edited.

### D83
**Alarms are listed by what rings next** · 2026-12-31

Replaces the order by set name, repeat days and time.
- **Why:** the first thing to know is what rings next. A skipped alarm at the top reads as one that will ring.
- **Turned down:** moving a set down when "I'm awake" is turned on, like a skip. The switch that takes it back would
  leave from under the finger. All alarms with no set in one group, because one of them would then pull the rest up.
- **Limit:** rows change place during the morning, as alarms ring.

### D82
**"I'm up" shows from an hour before a set's first alarm until its last** · 2026-12-31

- **Why:** earlier, the likely reason to tap it is a mistake in the night. After the last alarm there is nothing left to quiet.
- **Turned down:** showing it greyed out the rest of the day, which is one more thing on a crowded screen.
- **Limit:** someone who is up more than an hour early has to wait, or turn on Skip today before 4 AM.

### D81
**"I'm up" is a switch that lasts until the set's last alarm** · 2026-12-31

It takes the place of two buttons, "I'm up" and Ring again.
- **Why:** a button that turned into another button hid whether the set was on or silenced. People also go back to
  sleep, so off has to bring back everything it took, a snooze included.
- **Why it ends at the last alarm:** the flat 4 hours outlived the alarms it was for. It still never reaches further than 4 hours.
- **Turned down:** keeping the switch on until it's turned off, which would silence the next day.
- **Limit:** with a wake-up set spread over more than 4 hours, its later alarms count as another wake-up, as before.

### D80
**One tap on a switch skips tomorrow** · 2026-12-31

Changes [D40](#d40), which had no single tap skip anything.
- **Why:** skipping everything is the common case, and a switch shows at a glance whether tomorrow is skipped. Since
  [D44](#d44) one tap acts everywhere else too, then says what's off with Undo. This does the same.
- **Turned down:** a switch that opens the list, because then it isn't on after it's tapped. Dropping the list, which is
  the only quick way to skip one set and not another.
- **Limit:** a stray tap can skip a morning. The line with Undo, the dimmed alarms and the Next line all say so.

### D51
**The app shows its own copy of the privacy policy** · 2026-12-31

[PRIVACY.md](../PRIVACY.md) is packed into the app when it's built, and both links open it there.
- **Why:** it reads offline, matches the version it came with, and sends nobody to a code page.
  One file means the app and the docs can't say different things.
- **Turned down:** a web page, which needs a host and a network. Writing the text again in Swift,
  which would drift. A Markdown package, because the policy uses only headings, bullets and links.
- **Limit:** an App Store listing needs a web address for the policy too. That is still to be chosen.

### D50
**Three sleep zones from sound: quiet, stirring and restless** · 2026-12-31

Quiet is up to 5% noise, stirring up to 15%, restless above. Each minute is averaged with the one before.
- **Why:** 15% is where smart wake starts to take noise for light sleep, so the colors and the alarm
  agree. 5% is 3 seconds in a minute. Both are named in one place, `SleepZone`.
- **Turned down:** light, deep and REM. A microphone can't measure them, and the names would claim
  it can. Cutoffs that follow each night, because then nights can't be compared.
- **Limit:** anyone else in the room counts too, and so does snoring. Nights under an hour are left
  out of the week, so a try-out doesn't pull the averages down.

### D49
**Ask for background processing so snoring is heard on a locked phone** · 2026-12-31

- **Why:** the detector knows made-up snoring from rustling at every loudness tried, so the silence
  comes from somewhere else. Developers report that since iOS 18 it fails once the phone locks, and that this
  background mode brings it back from iOS 18.2 ([Apple's forum](https://developer.apple.com/forums/thread/757715)).
- **Turned down:** starting the detector again in the background, because there's a report of that
  crashing the app, which would end the night. A lower cutoff than 60%, which can't help a detector that
  gives no answer. A sound model of our own, until a real night shows that this isn't enough.
- **Limit:** only a real, locked iPhone can show that it works. Apple hasn't documented it.

### D48
**A night is saved as it goes, every 5 minutes** · 2026-12-31

- **Why:** iOS can close the app at any time, and the whole night was in memory until it was stopped.
  Five minutes is the most that can be lost.
- **Turned down:** saving every minute, which writes the whole file, with every alarm in it, hundreds of times a
  night. A second file for tonight, which then has to be merged back without losing or doubling a night.
- **Limit:** a night cut short has no end time. It ends with the last minute saved, and says so.

### D62
**Zen starts with 5 chimes** · 2026-12-31

Each gap is a quarter of the one before, instead of 62%. The slider reaches down to 0.15.
- **Why:** 11 chimes bunch up at the end and sound like one. The old default was near the middle of the slider and
  nobody had chosen it, so saved alarms and recent timers that have it follow.
- **Turned down:** 7 chimes, which the slider could already do, but it was still more than wanted. Changing a timer that
  is running.
- **Limit:** in a 10 minute build-up, 7 and a half minutes are quiet after the first chime. Someone who chose the old
  default on the slider by hand gets the new one too, because the two can't be told apart.

### D61
**No switch for Zen chimes in silent mode** · 2026-12-31

They sound through silent mode while sleep tracking runs, as before. The alarm at the end always rings.
- **Why:** iOS leaves no dependable way to do it at other times, and a switch must not promise what it can't keep.
- **Turned down:** Critical Alerts, a permission Apple has to grant, which other makers of alarm apps report being
  refused. Keeping the app running and playing silence, which costs battery, ends when the app is closed and can
  be refused by App Review. A real alarm for each chime: since iOS 26.1 each one rings until it's stopped.

### D59
**Save, Start and Send are never grayed out. They go to what's missing** · 2026-12-31

- **Why:** a gray button says that something is wrong, but not what or where, and the missing part can be off screen.
- AM and PM still start empty, and stop you until you choose. Filling them in with the next hour would bring back the
  mistake the empty choice prevents.
- **Turned down:** a list of problems at the top, which still leaves the looking to you. An alert, which has to be
  closed first.

### D58
**Timers have no snooze** · 2026-12-31

- **Why:** a timer that's done is done, and one more minute was nobody's choice. With Stop alone there is nothing to
  hit by mistake.
- **Turned down:** a longer or adjustable snooze. Taking the button off timers that are already running, because that
  means setting them again in iOS, and a timer could get lost.

### D57
**The usual snooze is read from the alarms, not recorded** · 2026-12-31

Two of the last three used alarms with a snooze decide it, or else it's 10 minutes.
- **Why:** choosing a length twice shows a habit and choosing it once doesn't. Three are few enough that a new habit takes over
  quickly. Nothing has to be saved that isn't there already.
- **Turned down:** keeping a history of choices, which is data about a person. The last length used, which one
  unusual morning would change.
- **Limit:** deleting alarms can lose the habit. It's back after two more.

### D56
**An alarm can't be set for a later date any more** · 2026-12-31

Takes Once out of [D25](#d25).
- **Why:** most alarms are for the next time that hour comes around, or repeat. One choice fewer on every new alarm.
- **Turned down:** changing alarms that were saved with a date, because they have to ring on it.
- **Limit:** an alarm for one day next week isn't possible. A timer with an end time on that day is.

### D47
**"I'm up" ends every snooze in its set** · 2026-12-28

- **Why:** someone who is up doesn't want the alarm they snoozed. The button silenced the alarms
  still to come and left the snooze running, so tapping it seemed to do nothing.
- **Turned down:** ending only the snooze whose button was tapped, because a second snoozed alarm in
  the set would still ring. Taking "I'm up" off a snoozed alarm, because Cancel snooze leaves the rest of the set on.
- **Limit:** the Lock Screen has no Undo. After a stray tap there, Ring again brings back the set but not the snooze.

### D46
**A dimmed Lock Screen says when it rings, not how long is left** · 2026-12-27

- **Why:** iOS draws the seconds of a dimmed countdown as dashes, and apps can't turn that off. The
  ring time needs no seconds and stays true however long the screen is dimmed. It needs no day,
  because an iOS countdown is at most 24 hours long.
- **Turned down:** minutes left, like "2 min". iOS has no countdown without seconds, a written
  number goes stale, and rounded minutes are up to a minute off. Leaving the dashes, which read as broken.
- **Limit:** the time is on a clock, so someone who wants the time left has to wake the screen.

### D45
**Ideas are tried in ZenTest, a second app next to ZenAlarm** · 2026-12-25

A `try/` branch builds the same code with its own bundle ID, name, icon and TestFlight entry.
- **Why:** TestFlight keeps one build of an app on a phone. A second app lets two versions be
  compared on the same night, and an idea can fail without touching the alarms people rely on.
- **Turned down:** switching builds of the one app in TestFlight, which needs no setup but puts the
  idea in charge of the real alarms. A switch inside the app, which ships every idea to everyone.
  Copying the alarms over, because then everything rings twice.
- **Limit:** ZenTest has no Report back, because the report service accepts one app. One version
  at a time can be in ZenTest.

### D44
**The hold comes out. One tap acts, then offers Undo** · 2026-12-25

Replaces the hold in [D43](#d43). Its rule for what counts as losing a ring stays, for the Undo line.
- **Why:** tried on a phone for a day, the hold didn't work out. Undo and the two-step swipes
  stay, because they cost nothing when the tap was meant.
- **Turned down:** a shorter hold, which an ordinary long press sets off by accident. Keeping it
  behind a setting, which leaves two ways to do everything in the app people wake up by.
- **Limit:** one stray tap can silence an alarm again, and Undo helps only someone who notices.
  Other ways to stop that are tried away from this app first.

### D43
**Whatever takes a ring away needs a hold of 1.5 seconds, then offers Undo** · 2026-12-24

The hold is replaced by [D44](#d44). One rule for every screen, in [the spec](../../SPEC.md), section 17.
Adding or bringing back stays one tap.
- **Why:** someone's job can depend on waking up, and a half-asleep hand taps and swipes at
  whatever is there. 1.5 seconds is three times iOS's long press, so an ordinary press never gets
  there. Undo covers a thumb that rests on a button that long.
- **Why an earlier time counts:** an alarm moved from 6:30 to 1:30 rings, gets stopped, and
  nothing rings at 6:30. So the test is whether a ring still comes at its time.
- **Turned down:** "Are you sure?" questions, because a second tap comes as easily as the first.
  They're only for people who can't hold. A slider, which a sleepy swipe also does. Undo alone,
  which helps only someone awake enough to notice.
- **Limit:** iOS allows no hold on a ringing alarm or on the Lock Screen.

### D42
**TestFlight builds are signed at the upload, not when they're built** · 2026-12-24

Replaces the archive half of [D21](#d21). Signing is still automatic, and no certificate is stored.
- **Why:** a signed archive made a new development certificate on every run, until Apple's
  limit refused the next build. The upload signs with Apple's own App Store certificate.
- **Turned down:** revoking old certificates, which has to be repeated every few builds. Storing
  one certificate as a secret, which is one more secret to guard and renew.

### D41
**The holiday question comes at 8 PM, for US holidays worked out on the device** · 2026-12-24

It has no sound, and comes only when an alarm would ring. It covers the federal holidays, their
Friday or Monday off, the day after Thanksgiving, Christmas Eve and New Year's Eve.
- **Why:** a wrong question costs a glance, a missing one costs a lie-in, so days many people
  get off count too. Working the dates out needs no permission and collects nothing.
- **Turned down:** reading holidays from the calendar, which needs access to everything in it.
  A list from the internet. A button that skips everything straight from the notification,
  because it would also skip an alarm that isn't for waking up.
- **Limit:** other countries have no list yet, so there the question starts switched off.

### D40
**Skip tomorrow is one screen for the whole day, with everything ticked** · 2026-12-24

It fills in the same skip dates as skipping one alarm. Adds to [D8](#d8).
- **Why:** a day off is about the day, not one alarm, and skipping was hidden behind a swipe.
  After midnight "tomorrow" means the morning ahead, and the screen names the date either way.
- **Turned down:** a switch that pauses all alarms, which has to be switched back. Starting
  with nothing ticked, which adds steps to the usual case.

### D39
**The privacy policy is a file in this repo, shown by GitHub** · 2026-12-24

The app and Apple's form link to `docs/PRIVACY.md` on `main`.
- **Why:** it's public as soon as it's merged, changes in the same pull request as the app,
  keeps its own history, and needs no server or extra setting.
- **Turned down:** a GitHub Pages site, which looks plainer but is one more thing to switch on
  and look after. A page on the report server, which would be down whenever that is. The text
  inside the app only, because Apple's form needs a web address.
- **Limit:** the link breaks if this repo is made private or the file is moved. A test checks the file.

### D38
**TestFlight's own feedback is collected by a job in the private reports repo** · 2026-12-23

Every three hours a GitHub Actions job there files new TestFlight screenshots, notes and
crash logs as issues, next to the ones from Report back.
- **Why:** the job can write there with a token GitHub makes for each run, so only the App
  Store Connect key has to be stored. Its logs are private too.
- **Turned down:** a job in this repo, which would need a key to the private one and has
  public logs. The report server, which would then hold an Apple key next to other apps.
  Apple's webhooks, which need one more open address and still need the key to read the
  feedback.

### D37
**The Sleep tab stays, for Start sleep and past nights** · 2026-12-23

The wake time and smart wake moved into Alarms. Adjusts [D30](#d30).
- **Why:** Start sleep has to be one tap from anywhere, and past nights and their graphs
  need a home that isn't the crowded Alarms screen.
- **Turned down:** putting both at the top of Alarms.

### D36
**Reports go through a small service of our own to a private repo** · 2026-12-23

The app holds no key. Apple vouches for each report, and the service files it as an issue.
The details are in [the plan and threat model](../report-back.md).
- **Why:** this repo is public, and a key inside an app can be taken out.
- **Turned down:** a gist, which needs a key in the app. Issues in this repo, which anyone
  could read. Making this repo private, which ends its free build time.

### D35
**A timer longer than a day rings as an alarm** · 2026-12-23

Its end is set as a date, so it can be weeks away. Shorter timers stay system countdowns.
- **Why:** Zen countdowns could run for weeks, and moving them into Timers must not lose that.
  A system countdown is made for hours and fills the Lock Screen the whole time.
- **Turned down:** setting every timer as an alarm, which would take the countdown off the
  Lock Screen.

### D34
**What testers read is updated with every merge** · 2026-12-23

The build notes and the tester guide are the one source for what testers read, in
TestFlight too. A check stops an app change that leaves it out. A change testers wouldn't
notice says so in its commit message.
- **Why:** testers should never read about an app that has moved on.
- **Turned down:** a line for every merge even when nothing changes, which would bury the
  notes that matter.

### D33
**Three logs and a tester guide in `docs/`, and build notes that go to TestFlight by themselves** · 2026-12-23

Decisions live here, the full history in `CHANGELOG.md`, and short notes for users in
`BUILD_NOTES.md`, next to a tester guide. Each upload puts its notes in TestFlight's "What to Test".
- **Why:** testers need a few plain lines, and future work needs the reasons.
- **Turned down:** one file for everyone, which is too long for testers. Letting the
  workflow write build numbers back into the logs, which needs write access to `main`.

### D32
**Outside testers join through a public TestFlight link** · 2026-12-23

They get builds that were tried first, starting after the fixes from the first test.
- **Why:** a link is the easiest thing to share, and testers need no developer account.
- **Turned down:** email invites, which limit testing to chosen people.

### D31
**An update never costs you your alarms** · 2026-12-23

Files from older versions always load. One unreadable alarm can't take the rest with it,
and a file the app can't read is kept, never saved over.
- **Why:** rebuilding every alarm after an update would put people off the app.
- **Turned down:** starting with an empty list when the file can't be read.

### D30
**Sleep moves into Alarms** · 2026-12-23

Smart wake becomes a switch on any alarm.
- **Why:** today the wake time is set twice, once in Alarms and once in Sleep.
- **Turned down:** keeping the separate Sleep tab.

### D29
**Zen countdowns move into Timers** · 2026-12-23

A timer gets a build-up option that stays folded away until it's wanted.
- **Why:** both count down to an end time, so one screen can do both.
- **Turned down:** keeping the separate Zen tab.

### D28
**Start sleep sits in the middle of the tab bar** · 2026-12-23

Turning on smart wake also offers a bedtime reminder with a Start sleep button, and
there's a Start sleep action for Shortcuts.
- **Why:** iOS won't start the microphone by itself, so starting has to be one easy tap.
- **Turned down:** the top of Alarms, which is already crowded. Starting without opening
  the app waits for a test on a real iPhone, because it's reported to fail when locked.

### D27
**Smart wake follows the whole wake-up set** · 2026-12-23

The listening window ends at the set's first alarm, and nothing rings after its last. If
no light sleep is found, every alarm rings as set.
- **Why:** each alarm still rings when it was set to, and adding a backup alarm never
  moves the window.
- **Turned down:** ending at the midpoint of the set, because the first alarm would cut
  that window short. Choosing one alarm each night, which adds a step at bedtime.

### D26
**Alarms are grouped by named wake-up set** · 2026-12-23

One "Next" line sits on top. Sets come next, each under its name, then a divider and the
alarms with no set. Groups are sorted by repeat days, then time. A set must have a name.
- **Why:** names make a long list easier to read, and the Next line keeps the next alarm
  easy to find once the list is no longer in ringing order.
- **Turned down:** highlighting the next alarm in place, which can be scrolled out of view.

### D25
**Repeat has two rows: None, Once, Custom, then Weekdays, Weekends, Every day** · 2026-12-23

None rings the next time that hour comes around, then turns off. Once rings on a date you
pick. Adds to [D7](#d7). Once is gone again since [D56](#d56).
- **Why:** there was no plain way to say "don't repeat".
- **Turned down:** a single "Never" option next to the old presets.

### D24
**Snooze is a switch, off for new alarms** · 2026-12-23

Alarms already saved keep their snooze. Changes the default in [D10](#d10).
- **Why:** asked for after the first test. No reason was recorded.
- **Turned down:** none recorded.

### D23
**TestFlight versions start at 1.0** · 2026-12-23

- **Why:** the first upload went out as 1.0 by accident, so a build marked 0.1.0 counted as older.
- **Turned down:** 1.1, to keep those numbers free for real releases.

### D22
**The build number is the workflow's run number** · 2026-12-23

- **Why:** Apple refuses a build number it has seen before, and run numbers only go up.
- **Turned down:** letting Xcode pick the number, which hides it from the repo.

### D21
**Automatic signing, with one registered test device** · 2026-12-23

- **Why:** it's the smallest setup that works, and no certificate is stored in the repo.
- **Turned down:** forcing the distribution certificate, which Xcode rejects with automatic
  signing. Signing only at export worked once and was dropped as no longer needed. Manual
  signing, which means storing certificates.
- **Since then:** signing only at export is back, see [D42](#d42).

### D20
**The working rules live in the repo** · 2026-12-23

`STANDARDS.md` holds rules shared with other repos, `AGENTS.md` this project's own.
- **Why:** everyone who changes the code, person or agent, reads the same rules.
- **Turned down:** `CLAUDE.md` alone, which other agents wouldn't read.

### D19
**One app for iPhone and iPad** · 2026-12-23

- **Why:** both were always wanted. The iPad preview only came first because there was no
  developer account yet.
- **Turned down:** the Swift Playgrounds copy for iPad, where alarms ring only while the app is open.

### D18
**Every merge to `main` that changes the iOS app goes to TestFlight** · 2026-12-23

- **Why:** updates reach the test devices with nothing to start by hand.
- **Turned down:** starting each upload by hand.

### D17
**Fonts and colors** · 2026-12-11

Montserrat for titles, Gabarito for text, Inconsolata for every number. Light mode uses
the Tally palette, dark mode the original theme, with blue buttons.
- **Why:** fixed-width numbers are the owner's preference. White text on the original white
  dark-mode buttons would be invisible. No reason is recorded for the other choices.
- **Turned down:** none recorded.

### D16
**The world clock takes any place by name, and comes last** · 2026-12-11

- **Why:** Apple's list has suburbs of big cities but not small towns. It's a nice extra,
  so it shouldn't be the first screen.
- **Turned down:** a fixed list of cities. A stopwatch was left out as rarely used.

### D15
**Sleep tracking listens with the microphone, on the phone only** · 2026-12-11

Sound is never uploaded. Since [D71](#d71) it can be recorded, if someone asks for it. A real alarm
at the set time is always there too.
- **Why:** it needs no other device, and a missed light-sleep wake-up can't make you late.
- **Turned down:** relying on an Apple Watch.

### D14
**Zen chimes are notifications, and the end is a real alarm** · 2026-12-11

While sleep tracking runs, the app plays the chimes itself. Android plays them at alarm volume.
- **Why:** on iPhone every real alarm takes over the screen until it's dismissed.
- **Turned down:** a real alarm for every chime.

### D13
**Zen countdowns work at any length** · 2026-12-11

Chimes come closer together toward the end, spaced by the golden ratio, from 10 minutes to weeks.
The spacing is replaced by [D62](#d62).
- **Why:** it's modeled on the Zen Alarm Clock, whose build-up lasts about 10 minutes.
  Stretching it lets you hear a deadline coming.
- **Turned down:** the fixed 10 minutes.

### D12
**Timers can be set by end time, and always show it** · 2026-12-11

End-time timers stay out of Recent, because their lengths are one-offs.
- **Why:** Apple's Clock takes only a length, and shows the end only once you open the timer.
- **Turned down:** none recorded.

### D11
**Stopping one alarm in a wake-up set quiets the rest** · 2026-12-11

The quiet lasts 4 hours. Snooze doesn't do this. An "I'm up" button does it before the first ring.
- **Why:** once you're awake, the backup alarms are only noise.
- **Turned down:** none recorded.

### D10
**Snooze is always visible and can be undone, and looks the same everywhere** · 2026-12-11

On iPhone the system draws Stop itself, as a slider, so only Snooze can be matched there.
Android has two equal buttons. Timers have only Stop since [D58](#d58).
- **Why:** in Apple's Clock the two swap places between alarms and timers, and a snooze
  tapped by accident can't be taken back.
- **Turned down:** taking Snooze off the iPhone alert to avoid a button beside a slider.

### D9
**Old alarms and timers clear themselves** · 2026-12-11

Alarms turned off for 30 days and recent timers unused for 14 days go, unless pinned.
Recent timers are listed once each.
- **Why:** setting a new one is as quick as finding an old one.
- **Turned down:** keeping everything.

### D8
**Skipping a day leaves the alarm on and says when it's back** · 2026-12-11

- **Why:** turning an alarm off for a holiday means remembering to turn it on again.
- **Turned down:** none recorded.

### D7
**Weekdays, Weekends and Every day are one tap** · 2026-12-11

- **Why:** Apple's Clock makes you tap five days, then calls them "Weekdays".
- **Turned down:** choosing days one by one as the only way. It's still there as Custom.

### D6
**The app never picks AM or PM** · 2026-12-11

You can't save until you choose, and a line spells out when it will ring.
- **Why:** in Apple's Clock it can change while you scroll, and the alarm is 12 hours off.
- **Turned down:** a 24-hour clock, and a switch without the line that spells it out.

### D5
**No Mac: GitHub builds the apps** · 2026-12-11

- **Why:** there's no Mac to build on.
- **Turned down:** renting a Mac. Swift Playgrounds, which can't build the Lock Screen part.

### D4
**Alarms use AlarmKit, so iOS 26.1 or later** · 2026-12-11

- **Why:** only real system alarms ring through silent mode and Focus. The Snooze button
  style on the alert needs 26.1.
- **Turned down:** notifications as alarms, which stay silent on a muted phone.

### D3
**Two native apps, iOS first** · 2026-12-11

Swift on iOS and Kotlin on Android, following one spec. Replaces [D1](#d1).
- **Why:** no reason was recorded. Native code reaches AlarmKit directly.
- **Turned down:** one shared Expo codebase.

### D2
**Every rule in the spec answers a complaint about Apple's Clock** · 2026-12-11

The app opens on Alarms, for the same reason.
- **Why:** the aim is a full replacement for Clock.
- **Turned down:** using an existing alarm app.

### D1
**Start with Expo** · 2025-12-16, replaced by [D3](#d3)

- **Why:** not recorded.
- **Turned down:** none recorded.
