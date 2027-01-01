# ZenAlarm — spec

A replacement for Apple's Clock app (alarms, timers, world clock), plus a
Zen-style progressive alarm and overnight sleep tracking. Two native apps:
iOS (Swift, AlarmKit, iOS 26+) is the priority; Android (Kotlin) follows the
same rules.

Every rule below comes from a specific complaint about Apple's Clock app.

## 1. Navigation

- The app opens on **Alarms**. Tab order: Alarms, Timers, Sleep, World.
- The world clock is a working feature, but it is never the screen you land on.
- The screen title sits on the far left, with the `+` that adds a new entry on
  the same row at the far right (Alarms and World).
- An empty list shows a box that says so. Tapping the box starts a new entry,
  the same as `+`.

## 2. Setting a time: the app never guesses AM/PM

- An alarm's edit screen asks for its time, then its label, then its repeat.
- The 12-hour picker has an AM/PM control that starts **empty**. You can't save
  until you tap AM or PM. Scrolling the hour never changes AM/PM.
- A new alarm opens on the next full hour: at 6:14 it says 7:00. AM/PM stays empty. It rings at the
  start of the minute. The timer form and the bedtime reminder keep their own start.
- Under the picker, a plain-language line confirms the result:
  `Rings Tue, Dec 15 at 3:00 AM`, with `in 6 h 12 m` on the next line.

## 3. Repeat

- One-tap choices in two rows: **None, Custom**, then **Weekdays, Weekends, Every day**.
  - **None** rings the next time that hour comes around, then turns off. **Custom** has a toggle for each day.
- Setting an alarm for a later date is gone. One saved with a date still rings on it, and its
  edit screen still shows the date.
- The summary uses the preset's name. You never tap five days to get "Weekdays".
- New alarms start with None.

## 4. Skipping days (holidays, days off)

- "Skip next" or "Skip dates…" on any repeating alarm.
- The alarm row always says when it comes back: `Skipping Thu Dec 24 · resumes Mon Dec 28`.
  It says so as soon as the next ring or tomorrow is skipped, and still says when it rings next.
- The alarm itself stays on. Only those dates are skipped, and past skip dates
  are deleted automatically.
- **Skip tomorrow** (iOS only for now) is a switch under the Next line on Alarms whenever a
  repeating alarm is due that day. On, it skips all of that day's repeating alarms. Off, they're all back.
  - **Choose alarms**, beside the switch, lists them by wake-up set, all ticked. Untick a set or
    an alarm to let it ring. Save changes that day only.
  - The switch and the screen always name the day. From midnight to 4 AM, while something
    still rings that morning, it says **Skip today**: "tomorrow" is the morning ahead.
  - While some are skipped the switch is on and says `Skipping 3 of 4 tomorrow`.
  - No long swipe or notification skips an alarm by itself.
  - An alarm set for that one date isn't in the list. The screen says it still rings.
  - Smart wake and its bedtime reminder follow the alarms that are left (section 11).
- **Before a US holiday** (iOS only for now), a notification at 8:00 PM the evening before
  asks whether to skip. Tapping it opens the same screen for that day.
  - It has no sound, and comes only if an alarm would ring and none is skipped yet.
  - The 11 federal holidays count, with the Friday or Monday off when one falls on a
    weekend. So do the day after Thanksgiving, Christmas Eve and New Year's Eve.
  - The dates are worked out on the phone: no calendar access, no network.
  - A switch on the skip screen turns it off. It starts on where the region is the US.

## 5. Alarm list

- One line at the top says what rings next: `Next: 6:30 AM tomorrow`. iOS: while alarms aren't allowed in Settings,
  every screen says that nothing will ring, and none says when something would.
- Enabled alarms are in the order they ring next. A wake-up set stays together under its name and
  stands where its soonest alarm does. Alarms with no set go in between.
  - A skipped day counts, so a skipped alarm or set moves below what rings before it's back.
  - "I'm awake" doesn't count: the set stays where it is until its last alarm has passed.
- A line separates the groups, and Recent from them.
- An alarm whose next time is skipped is on but dimmed: its time and its switch.
- A set with smart wake on shows when it may wake you, `Smart wake zone 6:30 AM to 7:00 AM tomorrow`,
  under its name. An alarm with no set shows it in its row.
- **Recent**: disabled alarms used in the last 30 days, last used first.
  - Alarms that are the same in everything that can be set show once, and not while one of them is on. Nothing is
    deleted for it. Deleting, pinning or unpinning the row goes for all of them.
  - Alarms at the same time sit together, whatever else differs, where the last used of them is.
- Disabled alarms unused for 30+ days are deleted automatically unless pinned
  (star). The list says how to pin. Setting a new alarm is as fast as finding an old one.
- Pinning is done in the list, not on the edit screen. Editing a pinned alarm keeps it pinned.

## 6. Snooze

- Snooze is a switch on each alarm, **off for new alarms**. Turned on, it can be 1 to 60 minutes,
  picked from a menu. Alarms saved before this keep their snooze.
- **It starts at 10 minutes, or at your usual**: the length that at least two of the last three alarms
  you used have, among those with a snooze. The app reads that from the alarms and keeps nothing else about it.
- A snoozed alarm is always visible: in-app banner `Snoozed · rings 7:19 AM
  [Cancel snooze]`, plus a Lock Screen / Dynamic Island Live Activity with the
  same button. Snoozing by accident is undoable. For an alarm in a wake-up set the Live
  Activity has "I'm awake" as well (section 8), above Cancel snooze.
- **Timers have no snooze.** One that was set by an earlier version keeps its button until it ends.
- iOS: while an Always-On screen is dimmed, the countdown of a snooze or a timer says when it
  rings instead (`Rings 7:19 AM`), because iOS hides a dimmed countdown's seconds.
- If iOS isn't counting a snooze down after Snooze is tapped, the app sets a new alarm for the same time.

## 7. Stop and Snooze look the same everywhere

- Every alarm has identical alert buttons: same position, color, icon and label. Snooze: orange,
  `zzz` icon, "Snooze". A timer has Stop in the same place, and no Snooze.
- Stop and Snooze are the same kind of control: two equal-size buttons, never a
  slider next to a button.
- Android: the app draws the whole ringing screen, so this holds fully. Snooze is
  always the orange button on the left and Stop the red button on the right. Without a snooze the left
  stays empty.
- iOS limit: since iOS 26.1 the system draws the Stop control itself (a slider on
  the Lock Screen) and apps can only style the second button. ZenAlarm can't make
  Stop a button on iOS; it keeps Snooze identical for all alarms.

## 8. Wake-up sets ("I'm awake")

- Alarms can be grouped into a wake-up set (e.g. 6:30, 6:40, 6:50). A set must
  have a name (up to 40 characters). Typing a name another set has joins that set.
  Sets made before names existed are called `Set from 6:30 AM`, after their first
  alarm; editing the name on any of its alarms renames the set.
- **Stop** on any alarm in a set silences the rest of that set, through its last alarm in the next
  4 hours. Snooze doesn't. **I'm awake**, a switch on the set in the app and a button in the Live
  Activity, does the same thing without waiting for an alarm to ring, and ends any snooze in
  the set too. Other sets, alarms with no set and timers aren't touched. In the app it can be
  undone (section 17), snooze included.
- The switch shows from an hour before the set's first alarm until its last, and while one of its alarms
  is snoozed. While it's on, it always shows. It doesn't while the set's next alarm is skipped.
- The switch is on while the set is silenced, whichever of these silenced it. After the last alarm it
  silenced, it's off again by itself: it never reaches the next day.
- Turned off before that, the alarms still to come ring as set. iOS: a snooze it ended goes on too.

## 9. Timers

- Set a timer by **length** or by **end time** ("ends at 10:00 AM"; AM/PM must be
  chosen, same as alarms). An end time that already passed today means tomorrow.
  An end time can also be on any later day.
- While setting a timer, the end time shows live under the picker:
  `Ends at 10:42 AM · 35 min`. Running timers show their end time in the list.
- Pausing a timer moves its end time: while paused, `Ends at` keeps showing when
  it would ring if resumed now, and after resuming it stays there.
- If iOS doesn't pause, resume or cancel a timer when asked, the app asks again, then says so. It never shows
  a timer as running while iOS has it paused. Android's timers are the app's own, so it has no such step.
- A timer just started stands out: it goes to the top of Running, the screen
  moves to it, and for its first minute it's highlighted and says
  `New · running`. Every timer shows a bar of the time left.
- iOS: a timer over 24 hours long rings as an alarm set for its end date, because
  an iOS countdown is made for hours. It has no Lock Screen countdown, and
  pausing it takes the alarm off until you resume.
- End-time timers aren't added to Recent (their lengths are one-offs).
- Recent timers are deduplicated by duration, label and Zen settings: one row per
  distinct timer, most recently used first, at most 6 shown.
- Recents unused for 14 days drop off unless pinned.
- A finished timer can only be stopped. It has no snooze (section 6).

## 10. Zen progressive alarm (any time scale)

Based on the Now & Zen Zen Alarm Clock: instead of one loud alarm, a chime
strikes once, then again at shorter and shorter intervals until it rings
continuously at the end time.

- **Build-up on a regular alarm**: e.g. ring at 7:00 with a 10-minute build-up. It always uses the
  default steepness.
- **Build-up on a timer**, at any time scale: 10 minutes, an hour ("leave at
  5:00"), a day or a week ("flight Friday 6 AM"). One switch on the timer form,
  off until you turn it on. Settings: start of build-up (**right away**, or a
  chosen time before the end) and steepness (0.15 to 0.85, default 0.25). Starting
  right away strikes the first chime at once.
- **A build-up is never longer than the time left.** The timer form offers only the units that fit, and no
  unit picker when that's minutes alone. A start that no longer fits is shown and used as the most that does,
  in its own unit or the next smaller one. What was chosen comes back if the timer gets longer. With under a
  minute left, the build-up starts right away.
  - An alarm that rings once works the same. A repeating one keeps the length it was given: only its
    first build-up can be cut short.
- Pausing a timer stops its chimes, and resuming moves them with the end time.
- Zen used to be its own screen. Countdowns saved then are now timers with the
  same end and the same chimes.
- Chime k rings at `end − D·rᵏ` (D = build-up length, r = steepness).
  It stops adding chimes once the gap gets shorter than max(2 s, 0.3% of D),
  then the real alarm rings at the end. The default gives 5 chimes at any scale: for 10 minutes, at
  10:00, 2:30, 0:37, 0:09 and 0:02 before the end. Under 2:51 there is room for 4, under 43 seconds for 3.
- Alarms and recent timers saved with an earlier default follow the new one. A running timer keeps its own.
- Delivery: while the app is running (e.g. overnight sleep tracking) it plays
  the chimes itself, through silent mode. Otherwise the chimes are
  notifications, which are silent if the phone is muted. Each says when its alarm or timer rings, not when the
  chime itself does: "Rings at 7:00 AM", with the date if that isn't the day it comes. When that time moves, is
  paused or is turned off, the next ones follow it and those already shown go away. On Android a chime only
  sounds. The end of the build-up is always a real
  AlarmKit / Android alarm-clock alarm, so the deadline can't be missed.

## 11. Sleep tracking + smart wake

- Start tracking at bedtime, phone plugged in, app left running.
- iOS: microphone + Apple's built-in sound classifier (snoring, breathing,
  coughing) plus loudness-based activity. Android: loudness and snoring
  heuristics (less accurate, no built-in classifier).
- **Start sleep** is on the Sleep tab, with past nights and their graphs below it.
- iOS: pure silence from the microphone means that iOS sent nothing. It's a gap in the night, not a quiet room.
- iOS: a night is saved when it starts and every 5 minutes, so it isn't lost if the app closes. Such a
  night ends with its last saved minute and says that the end may be missing.
- iOS: when a call, an alarm or new headphones stop the microphone, the app listens again as soon as iOS lets it, at the
  latest when it's opened. Until then the Sleep screen says that it can't hear, and Zen chimes are notifications.
- Smart wake is a setting of an alarm, or of its whole wake-up set: how long before
  the set's **first** alarm it may ring (10 to 60 min). In that window, rising
  activity (a proxy for light sleep) starts a 3-minute Zen build-up, then an early
  alarm. It never rings after the first alarm's time.
- The alarms themselves stay as they're set. With no light sleep found, or if sleep
  was never started, they ring as usual. After an early wake they stay on until one
  is stopped, then stopping one silences the set (section 6).
- With smart wake on, nothing rings after the set's **last** alarm: a snooze that
  would end later isn't offered, or stops the alarm instead. An alarm with no set is
  both first and last, so it can't be snoozed.
- If several alarms or sets have smart wake on, Start sleep uses the next to ring.
  The Sleep screen shows which one, and it can be changed or turned off for the night.
- An alarm with smart wake can have a bedtime reminder: a notification the night
  before each ring, with a **Start sleep** button. The button opens the app, because
  phones only let the microphone start while the app is on screen. iOS also has a
  Start sleep action for Shortcuts, Siri and the Action button.
  - The reminder can have a **Snooze** button too, off until it's turned on. It starts at 10 minutes or at your
    usual, like an alarm's (section 6), but goes by reminders only. A wake-up set has one reminder, so it counts once.
  - A snoozed reminder never comes once its alarm has rung, or when that alarm was turned off or skipped
    since. If there's no time for another, it has no Snooze button.
- iOS: while it's tracking on battery, Sleep warns that no alarm rings once the battery is empty.
- If sleep can't start, the app says why.
- iOS: while it's tracking, Sleep says what rings next. With no alarm on, it says that nothing will wake you.
- Morning summary: time in bed, snoring episodes, activity graph.

The rest of this section is iOS only for now.

- **The graph** has a bar for each minute, as high as the share of it that was clearly louder than the
  quiet room, with a time scale and Low, Mid and High. Minutes with snoring are orange.
- **Snoring** is what Apple's detector is over 60% sure of. A night also says how sure it was at its
  surest, and for how long it gave no answer, so 0 episodes can be judged.
- **What does this graph mean?** is closed until it's tapped. It explains the bars, the peaks, snoring
  and the zones, and marks a good wake-up time on that night by smart wake's own rule: the first moment in
  the window before the alarm, or in the last hour of the night if smart wake was off. If there was
  none it says so, and marks the last one before that, if any.
- **The last 7 days** are shown one night at a time. A night that starts at 6 PM or later belongs to the next day.
- **Bedtime to wake-up** has a row for each of those days and the average time in each zone. The zones
  come from sound: **quiet** (up to 5% noise), **stirring** (up to 15%) and **restless**. They are never
  called sleep stages. Nights under an hour aren't counted.
- **Record loud moments tonight** is off, and goes off again after every night. Its text says that anyone in the
  room can be recorded. While it's on, the Sleep screen says so, counts the sounds and can stop the recording alone.
  - A sound starts when the room is over 5 times its quiet level, with 2 seconds from before. It ends after 4 quiet
    seconds or 20 in all. At most one every 2 minutes and 240 a night.
  - Each is a play button on the graph, and is listed with the detector's best guess if that is over 60% sure.
  - They stay on the device, out of backups and Report back. They're deleted after 7 days, with their night, or by hand.
  - Tracking, smart wake and alarms go on as usual if a sound can't be saved.
- **All saved nights** lists every night that's kept. Swiping one left offers Delete.

## 12. World clock

- Places go from furthest behind your time to furthest ahead. Your time sits in the middle of the
  screen, with earlier places above it and later ones below. If no saved place has your time, a row
  called `Here` takes the middle. It goes by the phone's own clock, never its location.
- Add any place by name ("Sandpoint, ID"), not just a fixed city list.
- Places at your own time are highlighted and say `Your time`, so the highlight isn't color alone.
- iOS resolves the place's time zone by geocoding. Android: name the place and
  pick its time zone from a searchable list.
- Under each name: the day there and the difference in hours, like `Today, -2 hours` and
  `Tomorrow, +5.75 hours`. At your own time it says `Today, -0 hours`.

## 13. Look

Carried over from the original Expo version of this repo.

- **Fonts:** Montserrat for screen titles and section headers (section headers
  uppercase at 50% opacity, like the old `Title` component); Gabarito for
  everything else. **Inconsolata** (monospace) for numbers: times, durations,
  countdowns and picker digits on their own, and numbers inside sentences too
  ("Rings again at **7:19 AM**", "Ends at **10:42 AM** · **35** min"), where the
  words stay in Gabarito. All three are SIL Open Font License; see `fonts/`.
- **Colors:** light mode uses the Tally palette (`will-harrison/tally`,
  `index.html`); dark mode keeps the original Expo theme (`app/constants/theme.ts`).

| Role | Light (Tally) | Dark (Expo) |
|---|---|---|
| Buttons, selected controls | `#1d3a5a` navy | `#0a7ea4` |
| Tint (links, icons, highlights) | `#2a6fb0` | `#ffffff` |
| Text | `#1f2a37` | `#ECEDEE` |
| Page background | `#f7f8fa` | `#151718` |
| Cards and rows | `#ffffff` | system dark row |
| Secondary text, icons | `#6b7583` | `#9BA1A6` |
| Dividers | `#e2e5ea` | system |
| Snooze banner | `#cdd5ea` | `#1f2a37` |
| "I'm awake" (success) | `#4c8a1a` | `#6fb43a` |
| Small words on what's wrong or missing | `#8f4700` | `#F59E0B` |
| Stop | `#b4462f` | `#DC2626` |
| Snooze | `#F59E0B` | `#F59E0B` |

- System alerts and the Live Activity use `#2a6fb0`, which reads on the light
  and dark Lock Screen.

## 14. Updates never cost you your alarms

- A file saved by any earlier version loads whole.
- If one entry can't be read, the rest still load.
- Whatever can't be read is kept in a copy of the old file. The app never saves
  an empty list over it.
- Alarms says so in a notice at the top. An alarm the app can't read keeps ringing:
  on iOS until you turn it off in that notice, on Android the next time it's due.
- If the saved file can't be opened yet (iPhones lock it until the first unlock
  after a restart), nothing is saved or rescheduled until it can.

## 15. Report back

- Every screen has a **Report back** button on its title row.
- A report has a type (bug, crash, confusing or idea), a note, and a screenshot if
  the tester adds one. Type and note are required.
- **Take a screenshot** puts the form away and leaves a small panel, so the tester
  can go to any screen, with a sheet open or not. They then choose Redo or Use.
- The form lists everything that will be sent, and shows the exact picture. Besides
  what the tester enters, that is the app version, iOS version and device model.
- Who handles a report is named on the form, on screen as it opens.
- A report that can't be sent stays on the phone, and the form says so. Closing the
  form or the app keeps the draft too.
- iOS only for now. Android needs Google's Play Integrity in place of App Attest;
  see `docs/report-back.md`.

## 16. Privacy

- The app sends nothing about the user off the device except a report they send and the
  place names they search for, which go to Apple.
- The [privacy policy](docs/PRIVACY.md) opens inside the app, offline, from the Sleep screen, where
  the microphone is used, and from Report back, where something is sent.

## 17. Whatever goes quiet says so

A half-asleep hand taps and swipes at whatever is there. In the app, one tap is enough for every
action, and whatever takes a ring away says so and can be taken back. iOS only for now; Android
must have it before its first release.

- **Afterwards** a line above the tab bar says what's off, with **Undo**. It stays until it's used,
  closed or something else changes. It comes after turning an alarm off, deleting it, Skip next,
  Skip dates, "I'm awake", Cancel snooze and cancelling a timer. Skip tomorrow has the line too, besides its switch.
- **So does saving an edit** that takes away a ring that was due at its time, turns snooze off or
  makes it longer: `Saved. It won't ring at 6:30 AM tomorrow any more.` An earlier time counts
  too: 1:30 instead of 6:30 rings in the night, not in the morning.
- **A swipe never acts by itself.** It shows its buttons, and one of them takes a tap. An alarm being set or changed
  can't be swiped away, only cancelled.
- **No Undo:** pausing a timer and stopping sleep tracking, because Resume and Start sleep are right
  there. Alarms the app can't read, because it can't set them again.
- **Not covered:** a stray tap that nobody notices. iOS also draws Stop and Snooze on a ringing
  alarm (section 7), and the Lock Screen has no room for Undo.

## 18. Nothing blocks without showing where

Save, Start and Send can always be tapped. If something is missing, nothing is saved, started or sent:
the form scrolls smoothly to the first thing in the way, where a message says what to do. iOS only for
now; Android must have it before its first release.

- This goes for every form, new ones included: an alarm (AM/PM, days, the set's name, the reminder's
  AM/PM), a timer (AM/PM or a length) and Report back (kind, words, and why it didn't send).
- With Reduce Motion on, it jumps there instead. VoiceOver moves to the message.
- A text field's name stays visible once it's filled in.

## Platform limits (cannot be fixed by an app)

- "Hey Siri, set an alarm" and the Health app's sleep schedule still use Apple's
  Clock.
- Only real alarms (AlarmKit / Android alarm clock) break through silent mode
  when the app isn't running; that's why Zen build-up chimes are notifications. iOS has no switch for
  this: a chime that gets through silent mode would need a permission Apple gives to few apps, or the
  app kept running all day, or a real alarm each time that rings until it's stopped (D61).
- Alarms with skip dates or in a wake-up set are scheduled as individual dates,
  21 days ahead. The schedule refreshes every time the app opens, every time
  an alarm rings, and in background refresh. If you never open the app and no
  alarm rings for 3 weeks, those alarms run out. Plain repeating alarms use the
  system's weekly repeat and never run out.
