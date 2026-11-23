# Job JOURNEYS-12: Count My Hours journeys, happy and bad, on web and Android; the judge walk

Worktree: `C:\Users\adria\projects\count-my-hours-j12` (branch `journeys12`) of the repo
`C:\Users\adria\projects\count-my-hours` (main a80e531). Write only `web/tests/e2e/*`, `android/app/src/test/*`,
`docs/JUDGES.md` and `docs/screens/` (pictures). Do not change app code; a fault you find goes in your final message
with the test that shows it.

## Read first (read only)

- The app spec: `C:\Users\adria\projects\shipatonv2-fb-lead\docs\contest-plans-2026-11-16\firebase-buildhybridai-2026\SPEC-G-PAY-CHECK.md`
  (sections 1, 3, 12).
- The model to follow, from Where Watts Go (read with `git -C C:/Users/adria/projects/where-watts-go show origin/main:<path>`,
  never write there): `docs/JUDGES.md`, `web/tests/e2e/judge-walk.spec.ts`, `judge-walk-bad.spec.ts`,
  `judge-walk.mjs`, `watts-journey.spec.ts`, `android/app/src/test/java/com/midknightltd/wherewattsgo/ui/JudgeWalkTest.kt`,
  `JudgeWalkBadTest.kt`, `data/JourneyTest.kt`.
- This repo: `web/tests/e2e/hours-journey.spec.ts` and `android/.../data/JourneyTest.kt` (already exist; extend, do not
  duplicate), `docs/receipts/` (the live site and APK the judges get), `PRIVACY.md`.

## What to build

1. `docs/JUDGES.md`: steps an outside reader follows on the live site and the Android APK, in the form of Where Watts
   Go's. It must include a device only step (airplane mode or no network: a typed shift line becomes a shift, and a
   pay stub check shows the gap, with no cloud call) and the cloud steps (the rule page read into rule cards, the note
   to payroll), each saying what the reader should see. Plain short sentences, no dashes between words, no AI tool or
   model brand names, links only from `docs/receipts/`.
2. The judge walk as a test on web (`judge-walk.spec.ts`, phone size and desktop size) and Android (`JudgeWalkTest.kt`):
   it follows `docs/JUDGES.md` step by step and fails if a step's expected text is missing. It checks that the walk
   shows the "On this device" chip on the device steps and the "In the cloud" chip on the cloud steps.
3. Bad path tests on both (`judge-walk-bad.spec.ts`, `JudgeWalkBadTest.kt`): a shift line with no time is refused; a
   stub value not in the stub stays blank; the cloud refused or offline leaves the record intact and queues nothing
   without a yes; Not now sends nothing. Each bad test must be shown failing with its guard turned off (say how in
   your final message), then passing.
4. Pictures for the judges at screen size, not full page (`page.screenshot()` without `fullPage`), phone 390x844 and
   desktop 1280x800, into `docs/screens/phone/` and `docs/screens/desktop/`, one per JUDGES.md step.

## Done check (from the worktree root)

Hold `C:\Users\adria\projects\gradle.lock` for Gradle (write `aw-shell-hours JOURNEYS-12`). Free memory 8 GB or more
before browser runs; headless only. `HYBRID_KIT=C:/Users/adria/projects/hybrid-kit-vendor node tools/fill-kit.mjs` first.

```bash
npm --prefix web test
npm --prefix web run build:e2e && npm --prefix web run e2e
(cd android && ./gradlew :app:testDebugUnitTest)
node tools/gates/public_text_gate.mjs
```

## Must not

Touch app code, `shared/`, `firebase/`, `configs/`, `ios/`, any secret, or other repos. Commit (the lane commits).
