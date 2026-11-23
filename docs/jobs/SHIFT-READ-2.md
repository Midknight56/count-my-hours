# Job SHIFT-READ-2: the shift line reads instantly by rules first, takes the break from the line, and never goes silent

Worktree: `C:\Users\adria\projects\count-my-hours-sr2` (branch `shift-read-2`) of
`C:\Users\adria\projects\count-my-hours`. Web and Android. iOS: do not edit; list each iOS file and the change it
needs in `docs/jobs/SHIFT-READ-2-IOS.md`.

## Why (a Chrome proof on 22 Nov, offline, on device model available)

S04 Add shift, line "Worked Tuesday Nov 17 from 9 am to 5:30 pm, 30 min unpaid lunch":
- 2 runs: after 80 s and 240 s nothing at all (no chip, no message, Start and End blank, Date still today).
- 1 run: times right, Unpaid break 0. `shared/logic/shiftCheck.ts` `checkShiftLine` accepts `break_min: 0` with no
  check against the line.
A kit fix (DEVICE-READ-LIMIT) puts a time limit on the device path; this job makes the app right on its own side.

## What to build

1. `shared/logic/shiftRules.ts` (new, pure, no model): `readShiftByRules(line, today, zone)` returns shifts or null.
   It reads the common forms only, and returns null for anything it is not sure of:
   - times: `9`, `9:30`, `9am`, `9 am`, `9:30 pm`, `17:30`, joined by `to`, `till`, `until`, `-` between digits, `from X to Y`;
     a bare end smaller than the start in the afternoon range reads as pm (`9 to 5:30` is 09:00 to 17:30);
     overnight (`10 pm to 6 am`) ends the next day; a shift over 16 hours is null.
   - day: none (today), `today`, `yesterday`, a weekday (the most recent one on or before today), `Nov 17`,
     `November 17`, `17 Nov`, `2026-11-17`; a weekday that disagrees with a written date is null.
   - break: `30 min`, `30 mins`, `30 minute`, `half hour`, `half an hour`, `1 hour`, `an hour`, `1.5 hours`, `45m`,
     with `lunch`, `break` or `unpaid` near it; `no break` or none is 0; `paid break` / `paid lunch` is 0.
   Golden fixtures `shared/fixtures/logic/shift_rules.json`: at least 30 cases, each with line, today, zone and the
   expected shifts or null, including the tour line "9 to 5:30, half hour lunch", the proof line above, the S04
   example, overnight, a weekday, two bad lines that must be null. Web and Android read the same file
   (Android: the Kotlin twin under `android/app/src/main/java/com/midknightltd/countmyhours/logic/`, as the other
   logic twins do, and a test that runs every fixture case).
2. `checkShiftLine`: when the line shows a break (the same break reader) and the model says a different value,
   the proposal takes the line's value; `break_min: 0` is no longer accepted when the line shows a break.
   Add the proof line with a model answer of 0 to `shared/fixtures/ai/f1_lines.json`.
3. S04 (web `web/src/logic/addShift.ts` and `screens/S04AddShift.tsx`; Android the same screen and data file):
   rules first; if they read the line, the fields fill at once with no model call and the source chip says
   "On this device"; else the device model as today. Any failure, refusal, timeout or empty answer shows
   "Could not read that line. Pick the times by hand." (new key `s04.could_not_read`) and moves focus to the Start
   field. Set `deviceTimeoutMs` for `f1_shift` to 20000 in the feature table (a reason in the table's note field if
   it has one). Never leave the screen with no message after Read shift.
4. Telemetry: the existing `shift_read` source gains `rules` (add it to the event table and PRIVACY.md event line).

## Red tests first (show each failing on the old code)

- shared: every fixture case of `shift_rules.json`; the f1 case with break 0 fixed to 30.
- web unit: a router stub whose device call never resolves (fake timers): S04 shows `s04.could_not_read` and focus
  is on Start; a rules line fills the fields with zero router calls.
- web e2e: the proof line fills Date 2026-11-17, Start 09:00, End 17:30, Unpaid break 30 with no model.
- Android: the same three as the web unit tests (Compose test).

## Done check (from the worktree root)

`HYBRID_KIT=C:/Users/adria/projects/hybrid-kit-vendor node tools/fill-kit.mjs` first. GAME_GUARD_ALLOW=1.
Hold `C:\Users\adria\projects\gradle.lock` for Gradle (write `aw-shell-hours SHIFT-READ-2`). Headless browsers only.

```bash
npm run test:shared && npm run typecheck
npm --prefix web test
npm --prefix web run build:e2e && npm --prefix web run e2e
(cd android && ./gradlew :app:testDebugUnitTest)
npm run gates
```
(release_gate faults for an unbuilt dist or APK and the iOS wiring fault are known and not yours.)

## Must not

Touch `ios/`, `firebase/`, `configs/`, `tools/rules-test`, `docs/receipts`, the kit, any secret, or other repos.
Commit (the lane commits).
