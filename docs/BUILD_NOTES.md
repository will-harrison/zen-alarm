# Build notes

What each TestFlight build changes, for testers. The next upload sends the top section to
TestFlight's "What to Test", with "What to try" from the [tester guide](TESTER_GUIDE.md).
Keep it to plain text and "- " lists. The full history is in the [change log](CHANGELOG.md).

## Next build

- Fixed: an alarm you turned off right after turning it on could still ring. Opening the app could also say that something went wrong when nothing had.

- Fixed: a timer you cancel on the Lock Screen no longer keeps running in the app.

- Fixed: after a moment with no sound from the microphone, the sleep graph could show an hour of noise, and smart wake could go by it.

- If alarms are turned off for ZenAlarm in Settings, every screen says that nothing will ring.

- Sleep tracking goes on after a phone call or when you connect headphones. Before, it stopped listening and didn't tell you.

- Swiping down on an alarm you're setting no longer throws it away. Use Cancel for that.

- Choose AM or PM and other small orange words are easier to read in light mode.

- The word on the timer's Start button is easy to read in light mode.

- The day buttons under Custom are easier to hit, and VoiceOver says their names.

- VoiceOver says an alarm's time in one piece, and that a tap opens it.

- VoiceOver reads out what you just turned off.

- A long swipe no longer deletes a night or a recorded sound by itself. Tap Delete after the swipe.

- An alarm says under Snooze when Smart wake takes the Snooze button away.

- If notifications are off, Zen build-up and reminders say that they can't reach you, and take you to the setting.

- Sleep tells you your next alarm while it's tracking, and warns you if no alarm is on.

- Sleep warns you when your phone isn't charging.

- The button that ends a night now says that your alarms stay on.

- Searching for a place tells you when there's no connection.

- If iOS doesn't accept an alarm, ZenAlarm says which one won't ring.

- The notes below settings are smaller, so the settings stand out.

- Small gray words are easier to read.

- With very large text, Alarms, the repeat choices, sleep graphs and World no longer cut off words.

- Pause and Cancel on a timer are bigger.

## 1.0 (172), January 1, 2027

- New Alarm opens on the next full hour. You still choose AM or PM.

- New alarms start with no repeat.

- Once is gone from Repeat. Alarms you already set for a date still ring.

- An alarm's label now comes before Repeat.

- To pin an alarm, slide it left in the list. Pin is gone from the edit screen.

- Snooze starts at 10 minutes, or at the length you use most.

- The bedtime reminder can have a Snooze button too.

- A wake-up set's name has a label.

- Save, Start and Send take you to what's missing, so you don't have to look for it.

- A Zen build-up can't be longer than the time left, and you only see the units that fit.

- Recent timers say how to pin one.

- Timers have no Snooze any more. One that was already running keeps it until it ends.

- A timer's label is now called Timer Name.

- Zen starts with 5 chimes instead of 11, on your alarms too. For more on a timer, slide Steepness to the right.

- A Zen chime's notification shows when your alarm or timer rings, not the time of the chime.

- If a timer doesn't pause, resume or cancel when you ask, ZenAlarm tries again and tells you.

- If your iPhone doesn't start a snooze, ZenAlarm sets it itself, so it still rings.

## 1.0 (157), December 31, 2026

- World: places are now in order of time. Your own time is in the middle, with places behind you above it and places ahead below. If none of your places has your time, a row called Here does. It goes by your phone's clock and never asks where you are.

- World: a place at your own time is highlighted and says Your time.

- World says how far apart you are in hours, like -2 hours. A place at your own time says -0 hours.

- Fixed: on the first of a month, World could say Tomorrow for a place where it was still yesterday.

- World: swiping a place shows Delete, and now needs a tap, so a stray swipe can't delete it.

## 1.0 (152), December 31, 2026

- New, and off until you turn it on: Record loud moments tonight, above Start sleep. Short sounds of loud moments show as play buttons on the graph, with a guess at what they are. They stay on your phone, are deleted after 7 days, and it's off again the next night. It can record anyone in the room, so tell them.

## 1.0 (151), December 31, 2026

- Fixed: a night you never stopped was lost if iOS closed the app, for example for an update. Nights are now saved every 5 minutes as they go. Nights that are already gone can't be brought back.
- Snoring may have shown 0 because iOS stops the sound detector when the phone is locked. This build asks iOS to keep it running.
- Each night now says how close anything came to snoring, and for how long it wasn't checked.
- The sleep graph has a time scale and High, Mid and Low.
- Tap What does this graph mean? under the newest nights for what the peaks are, how snoring is told from rustling, and a good wake-up time marked on your own night.
- New: swipe back through the last 7 days, one night at a time.
- New: a week from bedtime to wake-up, with your average quiet, stirring and restless time. These are estimates from sound, not sleep stages.
- Older nights moved to All saved nights, at the bottom of Sleep. Swipe one left there to delete it.
- Fixed: in light mode the words on Start sleep were too dark to read.
- The privacy policy opens inside the app and works offline.

## 1.0 (141), December 31, 2026

- The times on the Alarms screen, like Rings in 2 h 5 m, now keep up while the screen is open.
- Fixed: an alarm that rings only once didn't come back when you let its wake-up set ring again.
- Fixed: an alarm you changed while its wake-up set was quiet stayed quiet. It now rings when it says.
- Skip tomorrow is now a switch. Turn it on to skip everything tomorrow, and off to bring it all back. To skip only some, tap Choose alarms.
- I'm up is now a switch. It goes off by itself after a wake-up set's last alarm. Going back to sleep? Turn it off and the rest of your alarms ring again, a snoozed one too.
- I'm up only shows from an hour before a wake-up set's first alarm until its last one, or while you've snoozed one of them.
- I'm up doesn't show on a wake-up set whose next alarm you've skipped.
- I'm up is now called I'm awake, on the Lock Screen too.
- Alarms are in the order they ring next. One you've skipped moves down until it's back.
- There's a line between the groups on the Alarms screen.
- An alarm you've skipped is dimmed until it's back.
- A wake-up set with Smart wake on shows when it may wake you.
- Recent shows each alarm once, keeps the same times together, and puts the one you used last on top. Pinned alarms are kept, but no longer go first.
- The words under Recent say how to keep an alarm: slide it left and tap Pin.

## 1.0 (96), December 28, 2026

- Fixed: I'm up now ends a snooze too, on the Lock Screen and in the app. Before, the snoozed alarm stayed there and rang again. The other alarms in the set stay quiet for 4 hours, as before.
- Fixed: on a snoozed alarm in a wake-up set, the words on the Lock Screen buttons broke apart. The buttons are now one above the other.
- Fixed: a snooze could be missing from the Alarms screen while it was still running.

## 1.0 (91), December 28, 2026

- Fixed: when an iPhone with an Always-On screen dimmed, a timer's seconds turned into dashes. It now says when the timer rings, like Rings 11:18 AM. Snoozed alarms do too. Wake the screen to see the countdown.

## 1.0 (85), December 25, 2026

- Press and hold is gone. Turning an alarm off, skipping or deleting it, I'm up, Cancel snooze and stopping a timer are one tap again, so a stray tap can do them too.
- The line at the bottom still says what's off, with Undo.
- Skip tomorrow has its Save button back.
- Confirm with taps is gone from Settings, because nothing needs a hold any more.
- Fixed: tapping a holiday or bedtime reminder could close the app.

## 1.0 (79), December 24, 2026

- New: turning an alarm off, skipping or deleting it, I'm up, Cancel snooze and stopping a timer now take a press and hold, so you can't do it half asleep. A tap tells you how. Afterwards you can tap Undo.
- Skip tomorrow takes a hold now too, instead of Save.
- Saving an edit takes a hold too, if an alarm would stop ringing at a time it was set for. It says which one.
- If holding is hard, turn on Confirm with taps in Settings, under ZenAlarm.
- If a wake-up set is silenced, tap Ring again to bring it back.

## 1.0 (77), December 24, 2026

- New: Skip tomorrow, at the top of Alarms. Everything due that day starts ticked. Untick a wake-up set or an alarm to let it ring. They all come back by themselves the day after, or tap Undo.
- New: the evening before a US holiday, ZenAlarm asks if you want to skip your alarms. It makes no sound. You can turn it off at the bottom of the skip screen.
- Swiping an alarm right shows Skip next, and now needs a tap, so a stray swipe can't skip it.
- The Sleep screen says which day smart wake is for.
- New: a privacy policy. It's on the Sleep screen, and in Report back under What gets sent.
- Delete a night: swipe it left on the Sleep screen, then tap Delete.
- Report back now says who gets your report before you send it.

## 1.0 (58), December 23, 2026

- Smart wake is now a switch on an alarm. In a wake-up set it goes for the whole set, and can wake you before the first alarm.
- With smart wake on, nothing rings after your last alarm, so that alarm can't be snoozed.
- Turn on a bedtime reminder with smart wake. Its Start sleep button starts tracking.
- Start sleep also works from Siri, Shortcuts and the Action button.

## 1.0 (53), December 23, 2026

- New: a Report back button at the top of every screen. Pick bug, crash, confusing or idea, say what happened, and add a screenshot if it helps. You see everything before it's sent.

## 1.0 (49), December 23, 2026

- Zen is now part of Timers. Turn on Zen build-up when you set a timer, and the chimes speed up until it rings. The Zen tab is gone.
- Zen countdowns you had running are in Timers now, ending at the same time.
- A timer can end on a later day. Choose End time, then the day.
- Pausing a timer moves its Zen chimes too.

## 1.0 (43), December 23, 2026

- You can now read what changed in each build right here in TestFlight.

Also new since build 27:
- Your alarms are safe when the app updates.
- Fixed: an alarm with snooze off now rings, and smart wake never wakes you after your set time.
- Snooze is now a switch, and it's off for new alarms. Alarms you already have keep theirs.
- Repeat has a new choice, None: the alarm rings the next time that hour comes around, then turns off.
- Wake-up sets have names, and the Alarms screen says at the top what rings next.
- Pausing a timer moves its end time, and a timer you just started is easier to spot.
- A Zen build-up can start right away.
- Tap an empty list to add something.

## 1.0 (38), December 23, 2026

- Your alarms are safe when the app updates.
- Fixed: an alarm with snooze off now rings, and smart wake never wakes you after your set time.
- Snooze is now a switch, and it's off for new alarms. Alarms you already have keep theirs.
- Repeat has a new choice, None: the alarm rings the next time that hour comes around, then turns off.
- Wake-up sets have names, and the Alarms screen says at the top what rings next.
- Pausing a timer moves its end time, and a timer you just started is easier to spot.
- A Zen build-up can start right away.
- Tap an empty list to add something.

## 1.0 (27), December 23, 2026

- The app works the same as the first build. This one only fixes the version number, so updates reach you.

Known problems, fixed in 1.0 (38):
- An alarm with snooze off doesn't ring.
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
