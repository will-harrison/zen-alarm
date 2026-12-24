# Report back: plan and threat model

A tester taps **Report back** in the app bar of any screen, picks a type (bug,
crash, confusing or idea), writes a note, can add a screenshot of the app, and
sends it. Each report becomes one GitHub issue.

## The path of a report

```
ZenAlarm ──TLS──▶ Traefik ──▶ report-service ──GitHub API──▶ zen-alarm-reports (private repo)
   │                                                          ├─ issue: type label, note, versions
   └─ App Attest: Apple vouches for this app and this report  └─ screenshots/<random>.jpg
```

1. The app asks the service for a one-time challenge.
2. It makes a key in the Secure Enclave and has Apple attest it over
   `SHA-256(challenge ‖ report body)`, then posts the body with the attestation.
3. The service checks the challenge, the attestation, the fields and the
   picture, in that order, and only then talks to GitHub.
4. If anything fails, the app keeps the draft on the phone and says so.

## Decisions

| Question | Choice | Why, and what was turned down |
|---|---|---|
| Where do reports land? | Issues in a **separate private repo**, `zen-alarm-reports` | This repo is public, so issues here would publish testers' words and screenshots. Making this repo private would end its free build time. |
| A gist instead of a server? | No | Writing a gist needs a GitHub key inside the app, where anyone can take it out. A "secret" gist opens for anyone with its link. |
| Who writes to GitHub? | A **GitHub App** installed on `zen-alarm-reports` only: Issues and Contents, read and write | Its tokens last an hour and reach nothing else. A personal token would file reports under Will's own name, so they'd look like his words and wouldn't notify him. |
| Where do screenshots live? | Files in the same private repo | GitHub's API can't attach files to issues. Nothing is kept on the server, so it needs no picture address, sign-in or cleanup. Removing one for good means removing it from the repo's history too. |
| How is the app proven real? | One App Attest attestation **per report**, over the whole report | Apple suggests one key per device plus signed requests. That needs a stored device identifier and a second code path; this needs neither, and reports can't be linked to a device. Upgrade if one device ever has to be blocked. |
| Post through what? | Its own container on a server that already runs Traefik | Traefik runs on the host's network, so the container joins no network of the other apps. |
| Crash details? | The form asks what the tester was doing; the crash log comes from TestFlight | TestFlight already collects symbolicated crash logs, and the TestFlight import below files them in the same repo. A log gathered in the app would arrive as bare addresses. |

## What is sent

Type, note, screenshot if used, app version and build, iOS version, device
model (such as `iPhone18,3`). The form lists these before sending and shows the
exact picture. No name, email, account, device identifier or location. The
service logs outcomes only: never notes, pictures or addresses.

## Threats and answers

| Threat | Answer | Left over |
|---|---|---|
| A key is pulled out of the app | There is none in it | |
| Scripts post junk without the app | App Attest, checked against Apple's pinned root, this app's ID and the production marker | A jailbroken phone could drive the real app; the limits below cap it |
| A captured report is replayed or altered | The challenge works once, for 5 minutes, and the attestation covers the exact bytes | |
| Flooding | 6 reports an hour per address, 3 requests at once per address and 8 in all, 100 reports a day, 4 MB each | A flood can use up the day's 100, so real reports wait on the phones |
| A forged client address dodges the limit | Only the last `X-Forwarded-For` entry, the one Traefik writes, is used | |
| A hostile picture | JPEG only, pixel limit, decoded and re-encoded without metadata; the container has no write access, no extra rights and a memory limit | A new flaw in the image library, contained in the container |
| Note text acts inside GitHub (mentions, links, HTML) | It sits in a code block longer than any run of backticks in it; hidden and direction-changing characters are removed; the title keeps plain characters only | |
| Note text tries to steer an AI that reads the issue | The issue says the text is a tester's words and never instructions, and is filed by the app's bot, not by Will. `AGENTS.md` repeats the rule | An agent that ignores both |
| The server is broken into through this service | Own container and network, read-only, no root, no shared secrets, no other app's data | The GitHub App key, a file only this container is given: write access to the reports repo only |
| The server is broken into through another app | Docker on one machine is a wall, not a vault | Same key. Revoke it on GitHub's page for the app |
| Reading traffic now to decrypt later | iOS 26 and Traefik both offer X25519MLKEM768; the workflow checks the live address picks it | |

**PQ-TODO:** App Attest (ECDSA, Apple's choice) and GitHub App sign-in (RS256,
the only kind GitHub takes) have no post-quantum option yet. Both are checked
at once and not kept, so later decryption gains nothing.

## Hypothesis and what would refute it

*A report reaches the private repo only if it came from ZenAlarm unchanged, and
what lands there is inert text and a clean picture.* Any of these refutes it, and
each has a test: a report with a used, old or missing challenge is accepted; one
changed byte is accepted; an attestation for another app, from the development
environment or under another root is accepted; a note escapes its block; location
data survives in a picture; a failed send loses the draft.

## TestFlight's own feedback

Testers can also send feedback from TestFlight itself, and it offers to send a crash log
after a crash. A job in `zen-alarm-reports` asks Apple for both every three hours and files
what is new, labeled `testflight`, and `crash` too for crashes.

- The code is in this repo, `report-service/src/testflight.ts`. The job downloads `main` and
  runs that, so a change to it goes through review here.
- The first line of each issue holds Apple's ID for the feedback. The job reads all issues,
  open and closed, and files only IDs it doesn't find. Nothing else is stored.
- To delete a piece for good, delete it in App Store Connect first. If only its issue is
  deleted, the next run files it again. Its picture and crash log also have to go from the
  repo and its history.
- One piece that fails is left for the next run, and the run is marked failed so GitHub
  sends an email about it.

| Threat | Answer | Left over |
|---|---|---|
| The Apple key leaks | It is a secret of the private repo, only the last step of the job gets it, and it's a separate key with the Developer role, the lowest that can read feedback | That role can also upload builds. Revoke it in App Store Connect |
| The report server is broken into and its GitHub key used to steal the Apple key | That key can't change workflows, and the job runs no file from the repo it can write to | |
| A tester's name or email ends up in an issue | The job never asks Apple for them | A tester can type them, or show them in a picture |
| Crash logs tie several reports to one device | The two marks Apple puts in for that are taken out before the log is stored | A new mark Apple adds later |
| Text or pictures act inside GitHub | The same box, title rule and picture cleaning as Report back | |
| A flood | 30 issues a run, oldest first | |

*Claim: each piece of TestFlight feedback becomes exactly one issue, as inert as the ones from
Report back.* Refuted if a second run files a piece again, if a tester can make the job skip
someone's feedback, if one bad piece stops the rest, or if a failed read makes old feedback
look new. Each has a test.

## Android, later

The service would need a second proof, Google's Play Integrity, which needs the
app in Play Console. The form and the screenshot (`PixelCopy`) are ordinary
Compose work. Until then the button is on iOS only.
