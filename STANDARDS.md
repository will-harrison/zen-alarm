# Shared engineering standards

<!-- Copied from will-harrison/repo-standards, version 2026-12-24.2.
     Edit it there, never in a project repo; projects copy it verbatim. -->

Every change, by Claude, another agent or a person, follows these rules. Each
repo's `AGENTS.md` adds what is specific to that project. S1 and S2 happen
before any code is written; S10 is the review afterwards.

## S1. Before writing code: the smallest complete change

Adapted from the principles of Ponytail, the open-source "lazy senior dev"
agent skill by DietrichGebert (github.com/DietrichGebert/ponytail, MIT). The
best code is the code never written: solve the whole problem with the least
new code.

- **Map the scope first.** Read the task and the code it touches. List every
  place the change must reach (callers, tests, fixtures, config, exports) and
  what it could break or expose for users. That is the scope; extra features
  are not.
- **Climb the ladder and stop at the first rung that fully works:**
  1. Does it need to exist at all? Skip features, options and flexibility
     nobody asked for, and list them under **Ideas** in the PR. A vague
     request gets the smallest version that does the core job.
  2. Does the codebase already have it (a helper, component, pattern)? Use it
     the way the surrounding code does.
  3. Does the standard library or platform do it? Use that, unless the project
     has its own.
  4. Does an installed dependency do it? Use it. Never add a dependency for a
     few lines; a new one must be pinned and justified in the PR.
  5. Can it be one line a reader understands at a glance? Write one line.
  6. Otherwise, write the minimum code that works.
- **Lazy about the solution, never about the job.** Finish every part the task
  needs, including the callers, tests and fixtures the change touches.
- No abstractions, wrappers, options, config or "for later" code nobody asked
  for. Deletion beats addition. Keep the codebase's existing structure.
- The shortest working diff wins, once everything it must touch is known. A
  clever one-liner that needs decoding is not short. Between equal options,
  take the one that is correct on edge cases.
- A bug fix finds every caller first, then fixes the root cause once.
- A shortcut with a known limit gets a comment:
  `shortcut: <the limit>, <when to upgrade>`.
- **Never cut:** validation at trust boundaries, error handling that prevents
  data loss, security, accessibility, or anything the user asked for.

## S2. Before writing code: state the hypothesis and try to break it

Treat every change as a hypothesis, not as the best first implementation.
Following the scientific method, the attempts to disprove it are designed
before the code exists, and the change is accepted only after they fail.

1. **State the hypothesis.** Write in a sentence or two what the change will
   claim: what it does, for which inputs, and what it leaves unchanged. This
   goes in the PR description.
2. **Say what would prove it wrong.** List the observations that would refute
   the claim: an input that gives the wrong result, a user who sees data that
   isn't theirs, a slower path, a broken existing behavior.
3. **Compare at least one alternative.** Name another way to build it and why
   the chosen one is kept. If the alternative is simpler or safer, choose it.
4. **Write the tests that would break it, first.** Before the implementation,
   write tests that fail if the claim is false: edge cases (empty, zero,
   maximum, duplicates, time zones and date boundaries), invalid and
   adversarial input, concurrency, and the paths the change must not touch.
   Run them and see them fail for the right reason. A test that cannot fail
   proves nothing.
5. **Then implement** the smallest change (S1) that makes those tests pass.
6. **If a test refutes the claim,** fix the code or narrow the claim. Never
   weaken the test.
7. **Accept provisionally.** A change that survives is accepted until new
   evidence says otherwise. A later bug is a refutation: add the test that
   would have caught it.

## S3. Follow the idioms already in the repo

- Read the README, `AGENTS.md` and `docs/decisions/` before changing code.
- Use the language, framework, file layout, naming, error handling and test
  style the repo already uses. Do not introduce another framework, ORM,
  linter or test runner.
- Do not disable a lint rule or compiler check to get green. A suppression
  needs a comment naming the reason.
- Comments explain why, not what.
- A decision that future work must respect (a host, a database shape, a
  library choice) gets an entry in `docs/decisions/README.md`: what was
  chosen, why, and what was turned down. One that needs more room gets its
  own `docs/decisions/NNNN-title.md`, linked from its entry.

## S4. Security checklist for every change

- **Secrets:** never commit a real secret, key, connection string or password,
  including in tests, fixtures, logs or docs. Secrets come from the
  environment or the CI and hosting secret stores. Logs and error messages
  never include secret values.
- **Input:** validate every external input at the edge (requests, env vars,
  files). Bound string lengths and number ranges.
- **SQL:** parameterized queries only. Never build SQL by string
  concatenation. Identifiers from input are checked against a fixed list.
- **Auth:** every route that serves private data checks the session. Compare
  secrets in constant time. Cookies are `HttpOnly`, `SameSite` and `Secure`
  over https.
- **Dependencies:** pinned exactly, installed from the lockfile. Check a new
  package's maintenance and download history before adding it.
- **Errors:** never return stack traces, SQL or internal ids to the client.

## S5. Post-quantum by default, applied liberally

Rule: anything that needs protection against a future quantum computer gets
it from the start. When in doubt, choose the post-quantum or hybrid option.

- **Key exchange and encryption to a public key:** ML-KEM (NIST FIPS 203),
  ideally as a hybrid with X25519 (for example `X25519MLKEM768`).
- **Signatures** (signed tokens, webhooks, release artifacts, anything a third
  party verifies): ML-DSA (FIPS 204), or SLH-DSA (FIPS 205) where key and
  signature size don't matter. No new RSA or ECDSA/Ed25519 signing.
- **Where to get them:** prefer the platform's standard crypto library over a
  new package. If no maintained library supports the post-quantum option yet,
  use the best classical option, add a `PQ-TODO:` comment saying what to
  switch to, and list it in the PR.
- **Symmetric crypto and hashes are already fine** at 256 bits: AES-256-GCM,
  HMAC-SHA-256, SHA-256, SHA-384. A quantum computer only halves their
  effective strength, so they are not the main quantum risk. Never use
  AES-128, MD5 or SHA-1 for anything new.
- **Passwords** are not a quantum problem: if passwords are stored, hash them
  with scrypt or Argon2id, never a plain hash.
- **TLS and SSH:** keep defaults that offer the hybrid post-quantum handshake.
  Do not pin groups, ciphers or key exchanges in a way that removes it.

## S6. OpenDyslexic font option in every app

Every app with a user interface offers OpenDyslexic as an optional font, by
default, from its first release.

- **Toggle:** a visible setting switches between the default font and
  OpenDyslexic, and the choice is remembered.
- **Overrides every font:** when on, OpenDyslexic replaces all default fonts
  in the app (body, headings, buttons, inputs, tables, numbers). It keeps the
  intent of the default styling: relative sizes, weights, spacing and
  capitalization. Adjust sizes or spacing per mode where OpenDyslexic needs it
  to read at the same size, rather than letting the layout break.
- **Walkthrough:** the app includes short in-app steps for setting
  OpenDyslexic as the system or browser default font on common platforms, and
  for setting it back.
- **Bundle the font files** with the app rather than loading them from a
  third-party server, and keep its open font license with them.
- **Test both modes** with tests that already define good text layout:
  - WCAG 2.2 success criterion 1.4.12 (text spacing): with line height 1.5x
    the font size, paragraph spacing 2x, letter spacing 0.12x and word spacing
    0.16x, no text is clipped, overlapping or lost.
  - The British Dyslexia Association style guide: body text at least 12 to
    14 pt (16 to 19 px), line spacing around 1.5, left-aligned, and no
    all-caps, italic or underlined body text.
  Apply those spacing rules in both modes, and run the app's own visual or
  layout tests in both modes too.

## S7. Styling: a component library on one theme, never Tailwind

- **Web apps built with React use Emotion**, through `@emotion/styled`'s
  `styled()` API (the same structure as styled-components). The theme is
  passed with `ThemeProvider` and global rules with `Global`, both from
  `@emotion/react`.
- **Structure: a component library plus local one-offs.**
  - Reusable components (buttons, inputs, tables, layout) live in a shared
    component library inside the app (in a monorepo, a `ui` package), styled
    from one theme that holds colors, spacing, font sizes and the font choice
    from S6.
  - Styling used by only one component lives next to that component, as
    named styled components in the same file or folder. Move it into the
    library once a second component needs it.
  - A component moves into a package shared between repos only once a second
    app needs the same component.
- **No Tailwind**, in new or existing code, including its plugins and
  `tailwind-merge`/`clsx`-style class builders used for it. To replace
  existing Tailwind, follow `tailwind-conversion.md` in
  will-harrison/repo-standards.
- **Projects that don't use React** keep the same structure with their own
  stack's tooling: a shared component library on one theme, and one-off
  styles scoped to and kept next to the component that uses them (for example
  scoped styles in Astro, Vue or Svelte, CSS modules with custom properties,
  or SwiftUI view modifiers on a shared theme).

## S8. What every repo contains

- `README.md`: what it is, how to run it, where env vars are described, how
  it builds and deploys.
- `STANDARDS.md` (this file, verbatim), `AGENTS.md` (project rules, read by
  every agent) and `CLAUDE.md` (two lines importing both).
- `.env.example` with placeholder values whenever the app reads env vars,
  and env vars validated at startup.
- `docs/`, kept current in the same pull request as the change (S11), with a
  privacy policy (S12).
- CI on every pull request and every push to `main`: install from the
  lockfile, typecheck, lint, test, build, plus a secret scan (gitleaks).
- `.github/dependabot.yml` with weekly, grouped updates and a cooldown.
- Folders by feature, not by file type: each feature keeps its components,
  logic, styles and tests together; shared pieces live in a library.
- Tests for new code sit next to the code they test (`thing.test.ts` beside
  `thing.ts`); a repo that already keeps a `test/` folder keeps it until that
  part is reworked.

## S9. Stack conventions

**TypeScript web apps**

- pnpm, with Node pinned in `.node-version`, `engines` and the
  `packageManager` field.
- TypeScript `strict`; no `any`, and no casts or non-null assertions to
  silence the compiler; handle the missing case instead.
- Biome for formatting and linting. Exception: Biome misreads Astro
  templates (it flags imports the template uses), so Astro files are left to
  Astro's own tooling.
- Vitest for unit tests; Playwright end-to-end tests in a top-level `e2e/`.

**Swift and iOS**

- An XcodeGen `project.yml` instead of a hand-edited Xcode project, because
  builds run on CI without a Mac.
- App logic lives in local Swift packages (for example `Packages/Core`) with
  their own tests; the app target stays thin.
- Swift Testing for new tests; XCTest only for UI and performance tests.
- Apple's swift-format for formatting.

**Other stacks** (Kotlin, Godot, plain HTML): the same principles with the
stack's standard tools; `AGENTS.md` names them.

## S10. Review checks that the change survived

A reviewer, human or agent, assumes the change is wrong somewhere and looks
for where, rather than reading it to confirm it works. Review checks that the
S2 hypothesis, refutation criteria, alternative and tests were done before the
code, that the tests really could fail, and tries at least one more way to
break it.

Checklist for every pull request:

- [ ] The PR states its claim, what would refute it and the alternative
      considered, and these came before the code.
- [ ] Tests were written first, could fail if the claim were false, and cover
      edge cases and adversarial input.
- [ ] Smallest complete change (S1); skipped extras listed under **Ideas**.
- [ ] Matches the repo's idioms; no new framework or unapproved dependency.
- [ ] Lint, typecheck, tests and the secret scan pass locally and in CI.
- [ ] Inputs validated; SQL parameterized; private routes check the session.
- [ ] No secrets or real customer data committed or logged.
- [ ] Nothing new is kept or sent about a person, or the PR says why the
      feature can't work without it, and `docs/PRIVACY.md` is still true (S12).
- [ ] Any crypto uses the post-quantum or hybrid option where one exists, or
      carries a `PQ-TODO` explaining why not.
- [ ] UI changes work and pass the layout tests in both the default and
      OpenDyslexic fonts (S6).
- [ ] Styling follows S7, with no Tailwind.
- [ ] The change log, build notes and decision log are updated (S11), and
      docs when commands, env vars or decisions change.
- [ ] The project checks in `AGENTS.md` pass.

## S11. Docs that move with every pull request

Every pull request updates the docs it makes wrong, in the same pull request,
never in a later one. These files live in `docs/`, with `docs/README.md`
listing them:

- **`CHANGELOG.md`** (every repo): a line under `## Unreleased` for every
  change to the app, linking its pull request and any decision.
- **`decisions/README.md`** (every repo): the decision log, newest first,
  numbered D1, D2 and so on (S3).
- **`BUILD_NOTES.md`** (apps with testers or users): what each build or
  release changes, in plain words for the people using it, plain text and
  `- ` lists only. Its top section is what the next build sends to its
  testers: TestFlight's "What to Test", Google Play's release notes, or a
  GitHub Release for a web app. A change nobody using the app would notice
  says `Testers: no change` on its own line in a commit message instead.
- **`TESTER_GUIDE.md`** (apps with testers): what the app is, what to try and
  how to send feedback.
- **`PRIVACY.md`** (every repo with an app or a site): the privacy policy (S12).

When the top section of the change log or build notes has already shipped,
rename it to its version or release, with the date, and start a new one.

A `logs` check in CI fails a pull request that changes the app without the
change log, or without the build notes where the repo has them. It also fails
one that adds code which looks like it keeps or sends data without `PRIVACY.md`;
if the policy stays true as it is, put `Privacy: no change` on its own line in a
commit message.

These docs are public in a public repo, and may be shared with testers from a
private one: no names, contact details (except the app's own address in
`PRIVACY.md`), device, team or key ids, server names, chat quotes or open
security problems.

## S12. Privacy: collect nothing unless the app can't work without it

An app collects no data about people unless a feature someone asked for can't
work without it. The aim is always to collect less, never more.

- **Before keeping or sending anything about a person,** look for a way to do
  without it: leave it out, keep it on their device, shorten it, or delete it
  sooner. If none works, the PR says what the data is, why the feature can't
  work without it and which of those was tried.
- **All of these count:** network calls, storage, server logs, crash reports,
  cookies, permissions, sign-in, analytics, fonts or scripts loaded from
  another site, the host, and platforms such as TestFlight.
- **`docs/PRIVACY.md` starts from "collects nothing".** Each exception names
  the data, why it's needed, exactly how it's used, who handles it and how long
  it's kept. What stays on the person's device and what leaves it are listed
  apart.
- **It's written from the code, never from intent,** and every line is true of
  the version it ships with. It names no person and gives no personal address.
- **Before an app opens to the public,** people can read the policy from the
  app or its store page.
