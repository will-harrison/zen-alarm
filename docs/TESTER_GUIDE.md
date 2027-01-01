# Tester guide

For anyone testing ZenAlarm with TestFlight. What changed in each build is in the
[build notes](BUILD_NOTES.md).

## About the app

ZenAlarm is an alarm clock, timer and sleep tracker for iPhone and iPad.

Alarms: you always pick AM or PM yourself, and the app tells you exactly when the alarm will ring. Skip tomorrow's alarms for a day off, and they come back by themselves. ZenAlarm asks the evening before a US holiday. Put several wake-up alarms in a set, and stopping one quiets the rest of the set. If you turn one off in the app, it says so, and Undo brings it back.

Timers: set a length, or an end time such as 10:00 AM, today or on a later day. Turn on Zen build-up and a chime repeats sooner and sooner until the timer rings.

Sleep: listens overnight for snoring, breathing and movement, and can wake you at a lighter moment before your alarm, if you turn on Smart wake for it. See each night as a graph, and your week from bedtime to wake-up. Sound is analyzed on your device and never uploaded. It is recorded only if you turn on Record loud moments for a night.

World: clocks for any place you can name.

This is an early test version, so please keep a second alarm set in another app for anything important. It needs iOS or iPadOS 26.1 or later.

## What to try

Thank you for testing ZenAlarm. Try whatever you'd really use. These help most:

- Set an alarm a few minutes ahead, turn on silent mode and lock your phone. Did it ring on time?
- The evening before a day off, turn on Skip tomorrow at the top of Alarms, or tap Choose alarms to skip only some. Did only those stay quiet, and did they ring again the day after?
- If ZenAlarm asked you about a holiday, was the question useful, and was 8:00 PM a good time?
- Turn an alarm off, then tap Undo in the line at the bottom. Is it clear what's off? Would you notice it half asleep?
- Put two or more alarms in a wake-up set and name it. Are the groups on the Alarms screen clear, and is what rings next on top?
- Turn on Snooze for an alarm in a wake-up set. When it rings, tap Snooze, then tap I'm awake on the Lock Screen. Does the snooze go away, and does the alarm stay quiet?
- Put a few alarms within the next hour in a wake-up set. Turn on I'm awake, then turn it off before the last one. Do the rest still ring? Leave it on another time: is it off again after the last alarm, and do they all ring the next day?
- Start a timer, pause it, then resume. Does the end time make sense?
- If your iPhone has an Always-On screen, start a timer, lock the phone and let the screen dim. Does it say when the timer rings, and does the countdown come back when you wake it?
- Start a 10-minute timer with Zen build-up on. How does the build-up sound? Pause it for a minute: do the chimes wait too?
- Set a timer that ends tomorrow or later. Does it show the right day?
- If you're up for it, turn on Smart wake and a bedtime reminder for a morning alarm, then tap Start sleep when it reminds you. Keep your phone plugged in near the bed. Were you woken at or before your first alarm, and did your alarms still ring?
- Track a night with your phone locked. In the morning, does Sleep say how close anything came to snoring, or that snoring wasn't checked?
- To test snoring quickly, tap Start sleep, lock your phone and play a snoring video next to it on another device for 2 minutes. Is there an orange bar?
- If you're curious what made a peak, turn on Record loud moments before Start sleep, and tell anyone else in the room. In the morning, tap a play button on the graph. Did it record the right moments, too many or too few?
- Open What does this graph mean? under your night. Is it clear, and does the marked wake-up time feel right?

If you had alarms before an update, check they're all still there.

Please keep a second alarm in another app while you test.

Tell me anything that confused you, even small things. Report back, at the top of every screen, is the quickest way.

## How to send feedback

In ZenAlarm, which is the quickest:

1. Tap Report back, the speech bubble at the top of any screen.
2. Pick Bug, Crash, Confusing or Idea, and say what happened.
3. To show a screen, tap Take a screenshot, go to that screen, tap Take picture, then Use. Tap Redo to try again.
4. Check what will be sent, then tap Send.

Your app version, iOS version and device model go along with it. Your name and email don't, unless you type them. If it can't be sent, it stays on your phone so you can try again. The privacy policy, on the form and on the Sleep screen, says who handles it.

Through TestFlight, which also works when ZenAlarm won't open. With a picture, from the screen where it happened:

1. Take a screenshot in ZenAlarm.
2. Tap the small picture in the corner, then Done.
3. Tap Share Beta Feedback.
4. Type what happened and what you expected, then tap Submit.

Without a picture:

1. Open the TestFlight app and choose ZenAlarm.
2. Tap Send Beta Feedback, then Don't Include Screenshot.
3. Type your feedback, then tap Submit.

Apple passes it on with some details about your device.
